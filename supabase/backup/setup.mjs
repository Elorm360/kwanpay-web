// Sets up the daily backup, once. Run it yourself, from the project folder:
//   node supabase/backup/setup.mjs
// It makes your backup key, a private kwanpay-backups repository, and a
// password for the read-only backup login. None of them are shown. Running
// it again is safe: it keeps the key and makes a new password.
import { spawnSync } from "node:child_process";
import { createHash, createHmac, pbkdf2Sync, randomBytes } from "node:crypto";
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import { createInterface } from "node:readline/promises";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));

/** What Postgres stores instead of a password. The password can't be worked
 * out from it, so it's safe in SQL that Supabase may log. */
export function scramVerifier(password, salt = randomBytes(16)) {
  const hmac = (key, text) => createHmac("sha256", key).update(text).digest();
  const salted = pbkdf2Sync(password, salt, 4096, 32, "sha256");
  const stored = createHash("sha256").update(hmac(salted, "Client Key")).digest("base64");
  return `SCRAM-SHA-256$4096:${salt.toString("base64")}$${stored}:${hmac(salted, "Server Key").toString("base64")}`;
}

export const passwordSql = (password) =>
  `alter role kwanpay_backup with login password '${scramVerifier(password)}';`;

function run(command, args, input) {
  const result = spawnSync(command, args, { input, encoding: "utf8" });
  if (result.error || result.status !== 0) {
    throw new Error(`${path.basename(command)} ${args[0]} failed. ${result.error?.message ?? result.stderr}`);
  }
  return result.stdout.trim();
}

function findOpenssl() {
  // Git for Windows brings one, but doesn't put it on the path.
  const git = spawnSync("git", ["--exec-path"], { encoding: "utf8" }).stdout?.trim() ?? "";
  const bundled = path.resolve(git, "../../bin/openssl.exe");
  return existsSync(bundled) ? bundled : "openssl";
}

function putFile(repo, target, content) {
  const url = `repos/${repo}/contents/${target}`;
  const current = spawnSync("gh", ["api", url, "--jq", ".sha"], { encoding: "utf8" });
  const body = {
    message: `Set up ${target}`,
    content: Buffer.from(content).toString("base64"),
    ...(current.status === 0 ? { sha: current.stdout.trim() } : {}),
  };
  run("gh", ["api", "--method", "PUT", url, "--input", "-"], JSON.stringify(body));
}

async function main() {
  const repo = `${run("gh", ["api", "user", "--jq", ".login"])}/kwanpay-backups`;
  const documents = path.join(homedir(), "Documents");
  const key = path.join(documents, "kwanpay-backup-key.pem");
  const lock = path.join(documents, "kwanpay-backup-lock.crt");

  if (existsSync(key) && existsSync(lock)) {
    console.log(`1. Keeping your backup key: ${key}`);
  } else if (existsSync(key) || existsSync(lock)) {
    throw new Error("Only one of the key and its lock is in Documents. Put the other back first.");
  } else {
    mkdirSync(documents, { recursive: true });
    run(findOpenssl(), ["req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-384", "-nodes",
      "-keyout", key, "-out", lock, "-days", "36500", "-subj", "/CN=KwanPay backups"]);
    console.log(`1. Made your backup key: ${key}`);
  }

  if (spawnSync("gh", ["repo", "view", repo]).status !== 0) {
    run("gh", ["repo", "create", repo, "--private", "--description", "KwanPay's locked daily backups"]);
  }
  if (run("gh", ["repo", "view", repo, "--json", "visibility", "--jq", ".visibility"]) !== "PRIVATE") {
    throw new Error(`${repo} is not private. Stopping.`);
  }
  putFile(repo, "README.md", "# KwanPay backups\n\nLocked daily copies, under Releases. How to open one: `docs/BACKUPS.md` in kwanpay-web.\n");
  putFile(repo, "backup-lock.crt", readFileSync(lock, "utf8"));
  putFile(repo, ".github/workflows/backup.yml", readFileSync(path.join(here, "workflow.yml"), "utf8"));
  console.log(`2. The private repository is ready: https://github.com/${repo}`);

  const password = randomBytes(32).toString("base64url");
  run("gh", ["secret", "set", "BACKUP_DB_PASSWORD", "--repo", repo], password);
  console.log("3. Made the backup login's password and stored it in that repository.");

  const sql = passwordSql(password);
  if (process.platform === "win32") {
    run("clip", [], sql);
    console.log("\n4. One line is copied. In Supabase, open the KwanPay project, SQL Editor, paste it and press Run.");
  } else {
    console.log(`\n4. In Supabase, open the KwanPay project, SQL Editor, and run this line:\n${sql}`);
  }
  const prompt = createInterface({ input: process.stdin, output: process.stdout });
  await prompt.question("   When it says Success, press Enter here to start the first backup. ");
  prompt.close();
  run("gh", ["workflow", "run", "backup.yml", "--repo", repo]);
  console.log(`\nStarted. It takes about five minutes: https://github.com/${repo}/actions`);
  console.log(`\nNow save copies of ${key}\nin your password manager and on a USB stick. Without it, no backup can be opened.`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(`\nStopped: ${error.message}`);
    process.exitCode = 1;
  });
}

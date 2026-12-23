# Admin sign-in

Every admin signs in with a password and a 6-digit code, either from an
authenticator app or sent to their email. There is no way to skip the second step: the session
cookie is only made after it, and cookies without it are refused.

- **First sign-in:** after the password, the admin chooses the app (scan a QR
  code) or email, enters a code, and is shown one recovery code to keep.
- **App or email:** the app is safer. A code by email stops someone who only
  has the password, but anyone who gets into the inbox can also reset the
  password. Turn on two-step sign-in for that inbox.
- **Lost phone or inbox:** the link under the code box takes the recovery
  code. It works once and clears the set-up, so the admin chooses again and
  gets a new recovery code.
- **Another admin's lost phone:** an owner opens them under Administrator
  accounts and chooses "Reset two-step sign-in".
- **Changing phones, or between app and email:** an owner does the same on their own account.

Until a new admin first signs in, or after a reset, only the password
protects the account. Set it up straight away.

Both kinds of reset sign the admin out everywhere and alert the phones in
`/admin/alerts`.

## If the only owner loses both the phone and the recovery code

Someone with access to the Supabase dashboard runs this in the SQL editor,
and the owner then signs in and sets up again:

```sql
select public.clear_admin_two_step(id, 'from Supabase')
from public.admin_users where email = 'the owner''s email';
```

## How it works

Supabase Auth holds the authenticator secret and checks codes
(`auth.mfa_factors`), and sends and checks the emailed ones (the Magic
Link template in `docs/AUTH_EMAILS.md`, which must contain the code).
`admin_users.two_step_email` marks who chose email. `lib/admin-two-step.ts` decides the next step, and
`/api/admin/login` repeats the password with each one, so nothing is stored
between them. Five code tries are allowed in 15 minutes. The recovery code
is kept only as a SHA-256 hash in `admin_users.recovery_code_hash`.
Database tests: `supabase/tests/admin_two_step_test.sql`.

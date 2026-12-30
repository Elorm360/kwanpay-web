-- Functions from earlier versions of KwanPay that no screen uses any more.
-- Signed-in people could still call them directly. They are closed, not
-- deleted: past migrations and the ledger tests refer to them, and granting
-- execute to authenticated again would reopen one.
revoke execute on function
  public.pay_operator_bill(text, text, numeric, text, text),
  public.initiate_stellar_usdc_payment(text, text, numeric, text),
  public.set_stellar_public_key(text),
  public.transfer_funds(text, numeric, text, text),
  public.convert_wallet_funds(text, text, numeric, text),
  -- Told anyone signed in whose wallet an ID belonged to.
  public.resolve_wallet_recipient(text)
from public, anon, authenticated;

// DEPRECATED: Xpress Wallet was a half-finished, never-verified wallet
// funding integration that sat unused alongside the real one (Monnify --
// see supabase/functions/monnify-payment/). Nothing in the Flutter app
// calls this function, and no webhook URL should be registered against it.
// Content replaced with this stub rather than deleting the file, since this
// connected project folder doesn't allow file deletion from this tool --
// delete the whole xpresswallet-webhook/ folder by hand if you want it
// fully gone, and run `supabase functions delete xpresswallet-webhook` to
// remove it from the deployed project too.
Deno.serve(async () => {
  return new Response(
    JSON.stringify({ error: "xpresswallet-webhook is deprecated and no longer active. Wallet funding uses Monnify." }),
    { status: 410, headers: { "Content-Type": "application/json" } }
  );
});

// Supabase Edge Function "delete-account": removes the signed-in user's account (App Store 5.1.1(v)).
// Their snapshot and entitlement rows go with it (ON DELETE CASCADE). The app deletes photos first.
import { createClient } from "npm:@supabase/supabase-js@2";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data, error } = await admin.auth.getUser(jwt);
  if (error || !data.user) return new Response("unauthorized", { status: 401 });
  const { error: delError } = await admin.auth.admin.deleteUser(data.user.id);
  if (delError) return new Response(delError.message, { status: 500 });
  return new Response(null, { status: 204 });
});

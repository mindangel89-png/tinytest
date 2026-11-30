// Supabase Edge Function: login-by-username
// Secrets required: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "Method not allowed" }, { status: 405, headers: cors });
  try {
    const { username, password } = await req.json();
    if (typeof username !== "string" || typeof password !== "string" ||
        username.trim().length < 3 || password.length < 8) {
      return Response.json({ error: "Tên đăng nhập hoặc mật khẩu không hợp lệ." }, { status: 400, headers: cors });
    }
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, service, { auth: { persistSession: false } });
    const { data: profile, error } = await admin.from("profiles")
      .select("email,status").ilike("username", username.trim()).maybeSingle();
    if (error || !profile) return Response.json({ error: "Thông tin đăng nhập không chính xác." }, { status: 401, headers: cors });
    if (profile.status !== "approved") return Response.json({ error: "Tài khoản chưa được giáo viên duyệt hoặc đang bị khóa." }, { status: 403, headers: cors });
    const authResponse = await fetch(url + "/auth/v1/token?grant_type=password", {
      method: "POST",
      headers: { "Content-Type": "application/json", apikey: anon },
      body: JSON.stringify({ email: profile.email, password }),
    });
    const payload = await authResponse.json();
    if (!authResponse.ok) return Response.json({ error: "Thông tin đăng nhập không chính xác." }, { status: 401, headers: cors });
    return Response.json(payload, { headers: { ...cors, "Content-Type": "application/json" } });
  } catch {
    return Response.json({ error: "Không thể đăng nhập lúc này." }, { status: 400, headers: cors });
  }
});
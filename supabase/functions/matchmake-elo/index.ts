// HADAL: The Trench Protocol — Authoritative ELO Matchmaker Edge Function
// Deploy via: supabase functions deploy matchmake-elo

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const BASE_ELO_WINDOW = 150;
const WIDEN_STEP_ELO = 50;
const WIDEN_INTERVAL_SEC = 5;

function generateAuthoritativeSeed(): number {
  const buf = new Uint32Array(1);
  crypto.getRandomValues(buf);
  return (buf[0] % 900000000) + 100000;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
      },
    });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const authHeader = req.headers.get("Authorization") ?? "";

    const userClient = createClient(supabaseUrl, Deno.env.get("SUPABASE_ANON_KEY") ?? "", {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: authData, error: authErr } = await userClient.auth.getUser();
    if (authErr || !authData.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });
    }

    const userId = authData.user.id;
    const body = await req.json().catch(() => ({}));
    const waitSeconds = Math.max(0, Number(body.waitSeconds ?? 0));
    const allowBotFallback = Boolean(body.allowBotFallback ?? false);

    const admin = createClient(supabaseUrl, serviceRoleKey);

    // Load caller's authoritative ELO & loadout
    const { data: profile } = await admin
      .from("profiles")
      .select("elo_rating, callsign, selected_pod_id, selected_cosmetic_id, equipped_deck")
      .eq("id", userId)
      .maybeSingle();

    const myElo = profile?.elo_rating ?? 1000;
    const eloWindow = BASE_ELO_WINDOW + Math.floor(waitSeconds / WIDEN_INTERVAL_SEC) * WIDEN_STEP_ELO;

    // Check if already matched while waiting
    const { data: existingQueue } = await admin
      .from("matchmaking_queue")
      .select("status, match_id")
      .eq("user_id", userId)
      .maybeSingle();

    if (existingQueue?.status === "matched" && existingQueue.match_id) {
      const { data: matchRow } = await admin
        .from("matches")
        .select("*")
        .eq("id", existingQueue.match_id)
        .single();
      const opponentId = matchRow.player_a_id === userId ? matchRow.player_b_id : matchRow.player_a_id;
      const { data: rival } = await admin
        .from("profiles")
        .select("id, callsign, elo_rating, selected_pod_id, selected_cosmetic_id, equipped_deck")
        .eq("id", opponentId)
        .maybeSingle();

      return new Response(
        JSON.stringify({
          status: "matched",
          matchId: matchRow.id,
          mapSeed: matchRow.map_seed,
          isBotFallback: matchRow.is_bot_fallback,
          rivalProfile: rival,
        }),
        { headers: { "Content-Type": "application/json" } },
      );
    }

    // Look for an eligible rival within +/- eloWindow
    const { data: candidates } = await admin
      .from("matchmaking_queue")
      .select("*")
      .eq("status", "searching")
      .neq("user_id", userId)
      .gte("elo_rating", myElo - eloWindow)
      .lte("elo_rating", myElo + eloWindow)
      .order("enqueued_at", { ascending: true })
      .limit(1);

    if (candidates && candidates.length > 0) {
      const rivalRow = candidates[0];
      const mapSeed = generateAuthoritativeSeed();

      const { data: matchRow, error: matchErr } = await admin
        .from("matches")
        .insert({
          player_a_id: rivalRow.user_id,
          player_b_id: userId,
          is_bot_fallback: false,
          map_seed: mapSeed,
          status: "active",
        })
        .select()
        .single();

      if (matchErr) throw matchErr;

      await admin
        .from("matchmaking_queue")
        .update({ status: "matched", match_id: matchRow.id })
        .in("user_id", [userId, rivalRow.user_id]);

      const { data: rivalProfile } = await admin
        .from("profiles")
        .select("id, callsign, elo_rating, selected_pod_id, selected_cosmetic_id, equipped_deck")
        .eq("id", rivalRow.user_id)
        .maybeSingle();

      return new Response(
        JSON.stringify({
          status: "matched",
          matchId: matchRow.id,
          mapSeed,
          isBotFallback: false,
          rivalProfile,
        }),
        { headers: { "Content-Type": "application/json" } },
      );
    }

    // Bot fallback after 15s wait
    if (allowBotFallback) {
      const mapSeed = generateAuthoritativeSeed();
      const { data: matchRow } = await admin
        .from("matches")
        .insert({
          player_a_id: userId,
          player_b_id: null,
          is_bot_fallback: true,
          map_seed: mapSeed,
          status: "active",
        })
        .select()
        .single();

      await admin.from("matchmaking_queue").delete().eq("user_id", userId);

      return new Response(
        JSON.stringify({
          status: "matched",
          matchId: matchRow?.id ?? crypto.randomUUID(),
          mapSeed,
          isBotFallback: true,
          rivalProfile: {
            callsign: "WARDEN-AI",
            elo_rating: myElo,
            selected_pod_id: myElo >= 1200 ? "pod_specter_mk4" : "pod_aegis_bastion",
            selected_cosmetic_id: "cosmetic_obsidian",
            equipped_deck: ["mod_silt_cloud", "mod_pressure_shear", "mod_emp_charge"],
          },
        }),
        { headers: { "Content-Type": "application/json" } },
      );
    }

    // Otherwise remain queued
    await admin.from("matchmaking_queue").upsert({
      user_id: userId,
      elo_rating: myElo,
      selected_pod_id: profile?.selected_pod_id ?? "pod_vespera_dart",
      selected_cosmetic_id: profile?.selected_cosmetic_id ?? "cosmetic_obsidian",
      equipped_deck: profile?.equipped_deck ?? ["mod_silt_cloud", "mod_pressure_shear", "mod_emp_charge"],
      status: "searching",
      match_id: null,
      enqueued_at: new Date().toISOString(),
    });

    return new Response(
      JSON.stringify({ status: "searching", eloWindow }),
      { headers: { "Content-Type": "application/json" } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: String(err) }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }
});

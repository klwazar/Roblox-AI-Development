# ОТКЛОНЕНО (27.10.2026) — 2D sticker-overlay для удара по мячу
Не production. Не импортировать, не переиспользовать визуальную форму. Хранится только для технического анализа и отката.

- `EH_FootballImpact_Test.client.lua` — удалённый из Studio LocalScript (`StarterPlayer.StarterPlayerScripts.EH_FootballImpact_Test`). Что из него полезно: синхронизация с касанием стопы (клип `V_Run_TurnKick` 0.405 с ≈ кадр 13.1; поверхность стопы ↔ центр мяча 0.50–0.52) и камеры 3/4 / сбоку (оси удара K).
- `eh_kick_contact/` — Art Pass 1, 14 кадров (отклонён).
- `eh_kick_hero/` — HERO_F05 (отклонён).
- `eh_kick_hero_ext/` — внешний RGBA-кадр и наложения (отклонён).
- **DEPRECATED asset:** `rbxassetid://131196180401025` (атлас Art Pass 1). Больше нигде не используется. Из аккаунта не удалялся.

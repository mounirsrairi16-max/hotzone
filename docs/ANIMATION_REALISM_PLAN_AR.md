# HOTZONE — خطة تطوير أنميشنات واقعية (مرجع لكل أنميشن)

الهدف: كل أنميشن في `hotzone_anims.glb` (79 مقطعًا) يطابق مرجعًا واقعيًا (صورة/كتيب عسكري).
لا تنقل إلى أنميشن قادم قبل التحقق من جودة الحالي (لقطة من اللعبة + فحص رقمي).

## منهج العمل
1. تعديل المقطع الإجرائي في `hz_anim_clips.py` / `hz_anim_clips2.py`.
2. إعادة البناء بمحرك Blender: `build_anims.py` → `verify_anims.py` (يجب `79/0`).
3. فحص رقمي: `anims_check.gd` / `anim_layers_check.gd` / `soldier_visual_check.gd` / `fpv_view_check.gd`.
4. فحص بصري: `render_action.py` أو `render_combo.py` (لقطة من GLB) + تشغيل اللعبة الحقيقية
   (`tests/playtest_capture.gd --mode fpv` و`--mode tpp`) ورؤية اللقطات.
5. تحديث حالة المقطع في هذا الجدول.

## مراجعة «Realism batch 1» (التزامات 459baa7..5cfa6c6) — ملغاة
رُوجعت في 2026-12-24 ووُجدت غير صالحة، فأُرجعت الملفات المعطوبة إلى `aa8c58e`:

- `game/soldier_visual.gd` قُصَّ من 913 إلى 234 سطرًا (دوال فارغة مثل `_update_state(): pass`).
  النتيجة: `game/match.gd` لا يُصرَّف (`_set_barrel_lock_weight() not found`) واللعبة لا تعمل.
- `tests/soldier_visual_check.gd` مشوّه (450 → 114 سطرًا) ولا يُصرَّف.
- `docs/character/work/hz_anim_clips2.py` ينقصه `clip_L_CROUCH_IDLE` → `NameError` ولا يمكن بناء المقاطع.
- لم يُبنَ GLB أصلًا: البصمة المعلنة في `anims_report.json` (`d04f7c05…`) لا تطابق
  الملف في المستودع (كان `1f271558…`)، والملف لم يتغير في هذه التزامات.
- الجدول كان يعلّم الصفوف 1–7 «مُصلح»، وهذا لم يكن متحققًا.
- `render_merged.py` المذكور سابقًا غير موجود؛ البديل `render_action.py` و`render_combo.py`.

## المرحلة 1 — الوقوف والاستعداد (L_IDLE + U_*_IDLE)

الحالة (2026-12-24): **جولة أولى منجزة، ولم تبلغ مستوى الألعاب المشهورة بعد.**

ما تغيّر:
- `L_IDLE`: وقوف رياضي (وزن أمامي خفيف)، تنفّس أعمق (دورتان لكل 3 ثوانٍ)، نقل وزن
  يمين/يسار أصغر. القدمان ثابتتان، الحلقة مغلقة (`loop_diff=0`)، الرأس بين 1.610 و1.619 م.
- `U_RIFLE_IDLE` + `U_{SHOTGUN,BOLT,LEVER,PISTOL}_IDLE`: تنفّس صدر، كتفان مسدودتان
  (`cl_l=-0.055`, `cl_r=+0.045`)، رقبة/ذقن مضمومة للنظر فوق الماسورة.
  أُبقي `w_hip()` على خط النظر حتى تبقى الماسورة مع خط الرمي:
  القياس في `soldier_visual_check`: زاوية الانحراف في الوقوف 3.7° (الحد 4°)، والمشي 0.0°.
- أُعيد بناء `hotzone_anims.glb`: 79 مقطعًا، `VERIFY_SUMMARY clips=79 fails=0`.

ما لم يُنجز بعد (يمنع اعتبارها «واقعية كالألعاب المشهورة»):
- لقطات اللعب الحقيقية تُظهر أن الوقوف/الحمل لا يزال بسيطًا، والوجه والخوذة تفاصيلهما ضعيفة.
- أثناء القفز/السقوط مع التصويب يظهر حمل يد واحدة `U_*_AIR` مع إطلاق نار
  (20 طلقة قفز + 8 سقوط من 142 في جولة TPP) — مظهر غير واقعي.
- 10 طلقات ظهرت بوضعية `U_RIFLE_MOVE` وهي تتصوّب وتتحرك جانبيًا (`L_WALK_L`).

## وميض الفوهة (إصلاح عرضي — 2026-12-24)
- كان مربعًا مسطحًا بلون بيج معتم (في منظور الشخص الأول والمقاتلين).
- صار نجمًا إضافيًا (Additive) نصف شفاف مولّدًا برمجيًا في `game/effects.gd`
  (`Effects.flash_material()`)، يستعمله `first_person_view.gd` و`soldier_visual.gd`.
- شوهد في لقطات اللعب: `fpv_11_fire.png` (AK) و`tpp_fire_07.png` (المقاتل Viper).

## بقية المراحل (جدول المتابعة)
| # | المقطع | الحالة |
|---|---|---|
| 1 | L_IDLE | جولة أولى (أعلاه) — ليست نهائية |
| 2 | U_RIFLE_IDLE + 4 فئات | جولة أولى (أعلاه) — ليست نهائية |
| 3 | L_WALK_F + 7 اتجاهات | بانتظار التحقق |
| 4 | U_RIFLE_MOVE + 4 فئات | بانتظار التحقق |
| 5 | L_SPRINT_F + FL/FR | بانتظار التحقق |
| 6 | U_RIFLE_SPRINT + 4 فئات | بانتظار التحقق |
| 7 | U_RIFLE_AIM + 4 فئات | بانتظار التحقق |
| 8 | U_RIFLE_RELOAD (ak47/mp5/m14/suomi) | بانتظار التحقق |
| 9 | F_DEATH_BACK/FRONT/HEAD | بانتظار التحقق |
| 10 | F_GRENADE_OVER/UNDER | بانتظار التحقق |
| 11 | F_MELEE_SLASH_L/R/STAB | بانتظار التحقق |
| 12 | L_FALL / L_JUMP / L_LAND / L_LAND_HARD | بانتظار التحقق |
| 13 | L_CROUCH_IDLE / L_CROUCH_F + 7 اتجاهات | بانتظار التحقق |
| 14 | L_TO_CROUCH / L_TO_STAND | بانتظار التحقق |
| 15 | F_SPAWN | بانتظار التحقق |
| 16 | U_*_AIR / U_*_RAISE (4 فئات) | بانتظار التحقق |
| 17 | U_BOLT_*/U_LEVER_*/U_PISTOL_*/U_SHOTGUN_* reloads | بانتظار التحقق |

## الفحوص بعد جولة المرحلة 1 (2026-12-24)
- `verify_anims.py`: 79/0 — `anims_check`: PASS — `anim_layers_check`: PASS
- `soldier_visual_check`: PASS — `fpv_view_check`: PASS — `headless_match`: PASS
- لعب فعلي (Xvfb + Vulkan برمجي، خريطة outpost، البذرة 11):
  - FPV: `FPV_FIRE frame_flash_seen=true`، `FPV_RELOAD delta=0.1086 m`، `FPV_MELEE/GRENADE flash_started=false`.
  - TPP (130 ث): 142 طلقة؛ `barrel_vs_aim_mean=4.7°` (طلقات التصويب 3.0°)؛
    `aiming_while_firing=123` منها `U_*_AIM=103`.
- بصمة GLB الجديد: راجع `docs/character/work/anims_report.json` (تُكتب عند البناء).

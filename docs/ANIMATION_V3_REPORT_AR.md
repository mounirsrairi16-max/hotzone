# HOTZONE — الإصدار 0.3.0: أسلحة منظور الشخص الثالث، تحسين الجري/القطري والسكين/القنابل، تفعيل الـ11 حركة، واختبار مباراة حقيقية

تاريخ: 2026-12-23. الإصدار: 0.3.0 (`version/code=5`) — الحزمة `HOTZONE.apk` على وسم `apk-latest`.
الأساس: `main` بعد `64c43e98` (توثيق الفحص البصري v0.2.2).

## 1. الخلاصة

| البند | النتيجة |
|---|---|
| مجسمات الأسلحة في منظور الشخص الثالث وربطها باليدين | ✅ 10 أسلحة تُعرض في `SoldierVisual` وتمسكها `hand_r`، والسكين/القنبلة في مقاطعهما |
| تحسين الجري والجري القطري | ✅ معاملات جديدة (طول خطوة، رفع رُكبة، تمايل رأسي، ميل قطري) + clamp للفخذ |
| تحسين حركات السكين والقنابل | ✅ إعادة كتابة `F_MELEE_SLASH_R/L`, `F_MELEE_STAB`, `F_GRENADE_OVER/UNDER` |
| تفعيل الـ11 حركة غير المستخدمة | ✅ 79 من 79 مقطعًا تختارها آلة الحالة (`anim_layers_check.gd`: PASS، `NOT WIRED (0)`) |
| اختبار مباراة كاملة (لاعب + بوتات) من داخل اللعبة | ✅ `tests/combat_capture.gd`: PASS — 6 لاعبين (3×3)، 6431 تكة، 35 مقطعًا رُصدت حيًّا، 5 لقطات قتال |
| فحوص بلا شاشة | ✅ `anims_check` / `character_check` / `headless_match` / `anim_layers_check` كلها PASS |
| APK جديد | ✅ بُني عبر `build-apk.yml` على `apk-latest` (§9) |
| هاتف/محاكي أندرويد حقيقي | ⛔ لم يُجرَ — لا يوجد جهاز أو محاكي هنا |

## 2. مجسمات الأسلحة في منظور الشخص الثالث

في `game/soldier_visual.gd`:

- **أي سلاح:** `update_from(state)` يقرأ `state.weapon()` (المعرّف: `ak47, mp5, m14, suomi, shotgun, m700, lever, m1911`) ويعرض ملفه `assets/models/weapons/<id>.glb` (10 ملفات موجودة: 8 أسلحة + `knife` + `frag_grenade`).
- **الربط بيد الجندي:** السلاح يُركَّب على `holder` ثم `holder.transform = skeleton * bone_pose(hand_r) * X * C`:
  - `X.basis = L^T * HF * GRIP_R^T` و`X.origin = L^T * palm_dir` — مشتقة من نفس إطارات Blender المستخدمة في توليد المقاطع (`GRIP_R`, `HF`, `L`)، أي قبضة اليد اليمنى في الـrig هي نقطة تثبيت المقبض.
  - `C = Basis((1,0,0),(0,0,1),(0,-1,0))` يحوّل اتجاه ملف السلاح (الفوهة −Z، الأعلى +Y، اليمين +X) إلى اتجاه سلاح الجندي.
  - تحقق رقمي: في `L_IDLE + U_RIFLE_IDLE` اتجاه الفوهة `(0.217, -0.359, 0.908)` والمتوقع `(0.30, -0.32, 0.90)`، والموضع على راحة اليد.
  - صحّح خطأ في `GRIP_R` (كان يحوّل المحاور خطأً؛ الآن `_frame_from((0, 0.30, -1.0), (-1, 0.22, 0.08))`).
- **السكين والقنبلة:** السكين يظهر بدل السلاح أثناء `F_MELEE_*` (يُخفى عند انتهاء المقطع)، والقنبلة (`frag_grenade`) تظهر أثناء `F_GRENADE_*` حتى 31 % من مدة المقطع (زمن الإفلات ≈ 0.30 ث).
- **الإخفاء:** لا سلاح عند الموت (`F_DEATH_*`) أو الظهور (`F_SPAWN`)؛ ويعود مع أول طبقة U بعد ذلك.
- **الاختبار:** `tests/soldier_visual_check.gd` أُضيف له فحص وجود السلاح وربطه (15/15 PASS).

## 3. تحسين الجري والجري القطري

في `docs/character/work/hz_anim_clips.py` (دورة القدم المشتركة لكل مقاطع الحركة):

| المعامل | القديم | الجديد |
|---|---|---|
| `stance` (تباعد القدمين) | 0.32 | 0.25 |
| `hs` (خطوة الفخذ) | — | 0.045 |
| `to` (وقفة القدم) | — | 0.12 |
| `theta_hs` / `theta_to` | — | −0.14 / 0.60 |
| `lift` / `lift_pow` | رفع عالٍ («نطّاط») | 0.15 / 1.3 |
| `x` (عرض القدم) | — | 0.088 (قطري 0.095) |
| `y_center` | 0.050 | 0.048 |
| تمايل عمودي | `0.050` | `-0.044 + 0.024 * cos(2*(ph - TAU*0.375))` |
| ميل قطري | لا يوجد | `+0.10*lat` في pelvis، `0.055/0.040/0.025*lat` في spine، `-0.045/-0.050*lat` في neck/head |
| تضخيم `U_*_SPRINT` | أعلى | 0.022 / 0.020 / 0.028 / 0.005 / 0.009 |
| clamp الفخذ | 0.001 | 0.015–0.029 (تجاوز 0.08 عند stance 0.32 فتراجعت) |

## 4. تحسين السكين والقنابل

أُعيدت كتابة `F_MELEE_SLASH_R` (24 إطارًا)، `F_MELEE_SLASH_L` (24)، `F_MELEE_STAB` (24)، `F_GRENADE_OVER` (20)، `F_GRENADE_UNDER` (20) في `hz_anim_clips2.py` بنفس أعداد الإطارات (لم تتغير أطوال المقاطع):

- وقفة استعداد `W_READY_POS=(-0.115, -0.125, 1.075)` واتجاه `W_READY_FWD=(0.30, -0.90, -0.32)`.
- خطوة مشي/طعن للقدم (lstep/heel)، دوران جذع، ثم إفلات عند ≈ 0.30–0.32 من المقطع.
- السكين يظهر في اليد اليمنى طوال `F_MELEE_*`، والقنبلة في اليد حتى الإفلات.

## 5. الحركات الـ11 التي كانت غير مستخدمة — أين فُعِّلت

| المقطع (11) | شرط التشغيل الآن | المكان |
|---|---|---|
| `U_RIFLE_AIM`, `U_SHOTGUN_AIM`, `U_BOLT_AIM`, `U_LEVER_AIM`, `U_PISTOL_AIM` | `state.aiming == true` — حقل جديد في `PlayerSimState` يُملأ في `sim/player_movement.gd` من `cmd.is_held(Held.AIM)`، ويُصفَّر عند الموت/الظهور | `sim/player_sim_state.gd`, `sim/player_movement.gd`, `sim/sim_world.gd`, `game/soldier_visual.gd` (`_update_upper`) |
| `L_TO_CROUCH` | انتقال stance من الوقوف إلى الانحناء من وضع السكون (قفل 0.36 ث) | `game/soldier_visual.gd` (`_update_lower`) |
| `L_TO_STAND` | انتقال stance من الانحناء إلى الوقوف من وضع السكون (قفل 0.36 ث) | نفس المكان |
| `U_SHOTGUN_RELOAD_START` | بداية تلقيم الشوتجن (`reload[slot] > 0` من الصفر) | `_update_upper` |
| `U_SHOTGUN_RELOAD_SHELL` | حلقة أثناء استمرار التلقيم (30 تكة لكل طلقة) | `_update_upper` |
| `U_SHOTGUN_RELOAD_END` | `reload[slot]` تعود إلى الصفر بعد `START/SHELL` | `_update_upper` |
| `F_MELEE_STAB` | ضربة سكين أثناء الجري للأمام (`sprinting` وسرعة أمامية > 4.5 م/ث)؛ وإلا تبادل `F_MELEE_SLASH_R/L` | `soldier_visual.gd` (`_full_pick`/`_melee`) |
| `F_DEATH_HEAD` | موت برصاصة رأس — حقل جديد `headshot_death` في `PlayerSimState` يُضبط في `sim/sim_world.gd` (`_kill`) | `sim/sim_world.gd`, `game/soldier_visual.gd` |

النتيجة: `tests/anim_layers_check.gd` → `state-machine coverage: 79 of 79 clips selected`، `NOT WIRED (0): []`، `ANIM_LAYERS_CHECK PASS (0 failed)`، مع فحوص جديدة لكل شرط من الشروط أعلاه (aim، انحناء/وقوف، START/SHELL/END، طعن أثناء الجري، موت برصاصة رأس).

## 6. نتائج الفحوص (بلا شاشة)

```
ANIMS_CHECK PASS (0 failed)
CHARACTER_CHECK PASS (12 checks, 0 failed)
ANIM_LAYERS_CHECK PASS (0 failed)      # coverage 79/79, NOT WIRED (0)
SOLDIER_VISUAL_CHECK PASS (15/15)
HEADLESS_MATCH_OK wall_ms=23381 ticks=1380 team_scores=[0, 2] winner=1 kills=2 hits=19 spawns=18
HEADLESS_CHECK PASS (player_slots=2 bot_slots=1)
```

## 7. اختبار المباراة الكاملة مع لاعب وبوتات — `tests/combat_capture.gd` (جديد)

السكربت يحمّل مشهد اللعبة الحقيقي `res://game/match.tscn` (الخريطة، HUD، منظور الشخص الأول، الجلسة المحلية بالبوتات) ويتركه يلعب:

- الإعداد: خريطة `outpost`، 3 ضد 3 (اللاعب المحلي + 5 بوتات)، صعوبة عادية، 8 دقائق، سلاح أساسي AK-47.
- الكاميرا: بعد حفظ لقطة منظور الشخص الأول (`fpv_game.png`) تُعطَّل كاميرا اللاعب وتُوضع كاميرا حرة بجانب **أقرب زوج أعداء** (أقل من 9.5 م). تُجرَّب 20 موضعًا حول الزوجين وتُختار أول واحدة يظهر فيها الاثنان من الصدر إلى الرأس وبلا جدار/حاوية بينهما (فحص أشعة فيزيائي + داخل إطار الكاميرا).
- التسجيل في كل إطار: مقاطع الطبقات L/U (أو F) لكل مقاتل، ومجسم السلاح الظاهر، وأحداث المحاكاة (إطلاق `action_seq`، تصويب `aiming`، تلقيم `reload[]`، جري `sprinting`، موت، رصاصة رأس `headshot_death`).

**النتيجة (تشغيل seed=11، 330 ث):**

```
COMBAT_DONE shots=5 wall_s=330.3 ticks=6431 phase=2
COMBAT_WEAPONS ak47=1314 shotgun=632 suomi=1339
COMBAT_ACTIONS aim_start=57 death=13 fire=1192 headshot_death=4 reload_start=42 sprint_start=69
COMBAT_CHECK PASS (shots=5, clips in combat=27, fighters rendered=5)
```

- **35 مقطعًا** ظهرت حيًّا في المباراة (كلها من الفئات المركّبة)، منها **27 مقطعًا** رُصدت والمقاتل على بعد أقل من 16 م من عدو:
  - سفلية: `L_IDLE, L_WALK_F/FL/FR/L/R/B/BR, L_SPRINT_F/FR, L_JUMP, L_FALL, L_LAND, L_LAND_HARD`
  - علوية: `U_RIFLE_IDLE/MOVE/SPRINT/AIM/AIR, U_SHOTGUN_AIM/AIR/MOVE/PUMP/SPRINT, U_SHOTGUN_RELOAD_START/SHELL/END, U_ak47_RELOAD, U_suomi_RELOAD`
  - كاملة: `F_DEATH_BACK, F_DEATH_FRONT, F_DEATH_HEAD (4 مرات رصاصة رأس), F_SPAWN` — في الإجمالي **13 موتة** و**4 رصاصة رأس** أثناء التشغيل.
- المجسمات الظاهرة: `ak47`, `shotgun`, `suomi` (سلاح البوتات الفعلي في الجلسة) — 5 مقاتلين مرسومين (كل البوتات).
- **ما لم يظهر في المباراة:** البوتات في هذه اللعبة لا تستعمل السكين ولا القنبلة، واللاعب المحلي كان واقفًا — لذلك `F_MELEE_*` و`F_GRENADE_*` و`U_PISTOL_*` و`U_BOLT_*` و`U_LEVER_*` و`U_mp5/m14_*` لم تُرصد في هذه المباراة تحديدًا؛ صحتها مغطاة بـ `anim_layers_check.gd` (79/79) ولقطات المحرك في `anim_capture.gd`.
- الأرقام في ظل عارض برمجي بلا كرت شاشة (llvmpipe، ~2–3 إطار/ث): 330 ث زمن حقيقي أعطت 6431 تكة أي 107 ث من زمن اللعبة (المحاكاة تتقدم بخطوة ثابتة لكل إطار مرسوم). على هاتف حقيقي الزمن أقرب إلى الزمن الحقيقي.

**لقطات القتال** (`docs/character/work/previews/ingame_combat.jpg`، ومنها في `files/`): 5 لقطات 640×480 من المباراة نفسها:

| اللقطة | الزوج | المسافة | ما يظهر |
|---|---|---|---|
| `fight_00` | Ghost × Wolf | 8.8 م | Ghost يهبط ويُلقّم AK-47 (المخزن في اليد)، Wolf يجري نحو العدو |
| `fight_01` | Ghost × Wolf | 7.2 م | Wolf يجري (suomi في اليد) وGhost يقترب |
| `fight_02` | Ghost × Wolf | 5.7 م | Ghost يمشي جانبيًا وهو يُلقّم، Wolf أقرب |
| `fight_03` | Ghost × Wolf | 4.6 م | Wolf متوقف يواجه، Ghost يمشي للخلف-يمين |
| `fight_04` | Ghost × Wolf | 3.6 م | مواجهة قريبة: الاثنان في إطار واحد والأسلحة في اليدين |

## 8. الصور المرفقة (في `files/`)

| الملف | المحتوى |
|---|---|
| `ingame_combat.jpg` | لقطات القتال الخمس من المباراة الحقيقية (§7) |
| `ingame_match.jpg` | لقطة منظور الشخص الأول + HUD من المباراة الحقيقية |
| `ingame_transitions.jpg` | 18 صف انتقال (منها `aim_rifle`, `reload_shotgun`, `melee_stab`, `death_head`) بالسلاح في اليد |
| `ingame_L_base.jpg`, `ingame_L_dirs.jpg` | مقاطع الحركة السفلية (الجري الجديد، القطري) مع السلاح |
| `ingame_U.jpg`, `ingame_R.jpg` | الطبقة العلوية والتلقيم/الدورات مع مجسم السلاح |
| `ingame_F.jpg` | السكين والقنبلة والموت والظهور (بالسكين/القنبلة في اليد) |
| `L_sheet.jpg`, `U_sheet.jpg`, `R_sheet.jpg`, `F_sheet.jpg` | صور Blender للمقاطع الـ79 مع السلاح |

## 9. APK

- `ci/export_presets.cfg`: `version/code=5`، `version/name="0.3.0"`.
- الدفع إلى `main` ثم workflow `build-apk.yml` ← إصدار `apk-latest`:
  https://github.com/mounirsrairi16-max/hotzone/releases/download/apk-latest/HOTZONE.apk
- لم يُثبَّت الـAPK ولم يُشغَّل على هاتف أو محاكي أندرويد؛ التحقق من نجاح البناء ومن وجود الإصدار على GitHub.

## 10. أوامر إعادة الفحص

```
cd work/anim_audit/hotzone
G=../../../tools/godot/godot
$G --headless --path . --import
$G --headless --path . -s res://tests/anims_check.gd
$G --headless --path . -s res://tests/character_check.gd
$G --headless --path . -s res://tests/soldier_visual_check.gd
$G --headless --path . -s res://tests/anim_layers_check.gd
$G --headless --path . -s res://tests/headless_match.gd

# مباراة حقيقية مع لقطات قتال (تحتاج عرضًا: على خادم بلا شاشة Xvfb + lavapipe)
$G --path . --display-driver x11 --rendering-driver vulkan --rendering-method mobile \
   --audio-driver Dummy --resolution 640x480 -s res://tests/combat_capture.gd -- \
   --out /tmp/hz_combat --secs 330 --frames 16 --seed 11

# إعادة توليد صور المحرك (79 مقطعًا + الانتقالات) ثم تجميعها
$G --path . --display-driver x11 --rendering-driver vulkan --rendering-method mobile \
   --audio-driver Dummy --resolution 480x360 -s res://tests/anim_capture.gd -- --out /tmp/hz_v3cap --only clips
$G ... -s res://tests/anim_capture.gd -- --out /tmp/hz_v3cap --only trans
python docs/character/work/compose_sheets.py /tmp/hz_v3cap docs/character/work/previews
# صور Blender (يتطلب anims_work.blend من build_anims.py)
source ../../blender_env.sh
"$BLENDER_EXE" -b --python docs/character/work/preview_anims.py -- all 5
```

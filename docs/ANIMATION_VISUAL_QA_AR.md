# HOTZONE — الفحص البصري داخل المحرك، سلامة الطبقات L/U/F، والانتقالات (79 مقطعًا)

تاريخ: 2026-12-23. (تقرير v0.2.2 — الأحدث: `docs/ANIMATION_V3_REPORT_AR.md`.) الأساس: `main` عند `93a250b`، ثم commit `ca7c7c6` (هذا الفحص + الإصلاحان + الصور)، ثم `e7b4cb52` (هذا التقرير وتحديث الملاحظات). النسخة 0.2.2 (`version/code=4`).

## 1. الخلاصة

| البند | النتيجة |
|---|---|
| كل المقاطع (79) مرسومة داخل محرك اللعبة على `SoldierVisual` الفعلي | ✅ 79/79، 5 لقطات لكل مقطع — `previews/ingame_*.jpg` |
| سلامة الطبقات L/U/F وعدم التعارض | ✅ 0 تعارض — `tests/anim_layers_check.gd` (PASS) |
| انتقالات آلة الحالة (14 سيناريو) | ✅ بلا قفزات، والأزمنة مقاسة في §5 |
| إصلاحان اكتُشفا بالفحص | `game/soldier_visual.gd` (§2) |
| مقاطع موجودة في المكتبة لكن آلة الحالة لا تختارها | 11 من 79 في v0.2.2 (§7) — **فُعِّلت كلها في v0.3.0** |
| تشغيل اللعبة الحقيقية (`game/match.tscn`) | ✅ 40 ث لعب آلي: صفر أخطاء سكربت، FPV + HUD + نتائج تعمل |
| بناء APK والنشر على `apk-latest` | ✅ (§8) |
| هاتف/محاكي أندرويد حقيقي | ⛔ لم يُجرَ — لا يوجد جهاز أو محاكي هنا |

## 2. ما تم إصلاحه في `game/soldier_visual.gd`

| # | المشكلة (اكتُشفت بفحص `anim_layers_check.gd`) | الإصلاح | الأثر |
|---|---|---|---|
| 1 | مقاطع `F_*` لا تُفتّح `Root` و`ball_l` و`ball_r`، فتبقى هذه العظام على وضع المشي/الانحناء السابق أثناء السقوط أو الضربة أو القنبلة | `_start_full()` تستدعي `_reset_f_unkeyed()` فتضع العظام الثلاثة على وضع الراحة قبل تشغيل مقطع `F_*` | وضع الميت/الضربة مطابق لمقطع `F` تمامًا (فرق 0.00000 في الاختبار) |
| 2 | زمن الهواء في القفزة لا يُحسب أثناء قفل `L_JUMP` (10 إطارات)، فسقوط 0.9 ثانية كان يُحسب 0.57 ثانية ولا يصل أبدًا إلى `L_LAND_HARD` (العتبة 0.75 ث) | `_update_lower()` تحسب `_air_time` أثناء القفل وهي في الهواء | قفزة قصيرة 0.5 ث ← `L_LAND`؛ سقوط 0.9 ث ← `L_LAND_HARD` |

الفحوص بعد الإصلاح: `ANIMS_CHECK PASS`، `SOLDIER_VISUAL_CHECK PASS`، `CHARACTER_CHECK PASS`، `ANIM_LAYERS_CHECK PASS`، `HEADLESS_MATCH_OK` (1380 تكة).

## 3. الأدوات المضافة

- `tests/anim_capture.gd`: يرسم داخل المحرك (يحتاج عرضًا حقيقيًا لا `--headless`) 79 مقطعًا × 5 لقطات + 14 سيناريو انتقال، ويكتب سجل التحولات `TR ...` (المقطع المختار في كل لحظة). التشغيل:
  `godot --path . --resolution 480x360 -s res://tests/anim_capture.gd -- --out /tmp/hz_caps [--only clips|trans]`
- `tests/anim_layers_check.gd`: فحص بدون شاشة لسلامة الطبقات L/U/F، التعارض، تجاوز `F` للطبقتين، وتغطية آلة الحالة. التشغيل:
  `godot --headless --path . -s res://tests/anim_layers_check.gd`
- `docs/character/work/compose_sheets.py`: يجمع لقطات المحرك في الصفائح `ingame_*.jpg` (Pillow).
- `docs/character/work/preview_anims.py`: صار يغطي الـ79 مقطعًا في 4 صفائح Blender: `L` (27) و`U` (30) و`R` (13) و`F` (9)، ويربط كل مقطع L مع `U_RIFLE_IDLE` (والعكس حسب الفئة) حتى يظهر السلاح في اليد.

## 4. الفحص البصري داخل المحرك — ملفات الصور

كل الصور في `docs/character/work/previews/`:

| الملف | المحتوى |
|---|---|
| `ingame_L_base.jpg` | 11 مقطعًا: `L_IDLE, L_WALK_F, L_SPRINT_F, L_CROUCH_IDLE, L_CROUCH_F, L_FALL, L_JUMP, L_LAND, L_LAND_HARD, L_TO_CROUCH, L_TO_STAND` (مع `U_RIFLE_IDLE`) |
| `ingame_L_dirs.jpg` | 16 مقطعًا: مشي 7 اتجاهات + `L_SPRINT_FL/FR` + انحناء 7 اتجاهات |
| `ingame_U.jpg` | 30 مقطعًا: 5 فئات سلاح × `IDLE/MOVE/SPRINT/AIM/AIR/RAISE` |
| `ingame_R.jpg` | 13 مقطعًا: تلقيم 8 أسلحة + `U_SHOTGUN_RELOAD_START/SHELL/END` + `U_BOLT_RACK, U_LEVER_RACK, U_SHOTGUN_PUMP` |
| `ingame_F.jpg` | 9 مقاطع كاملة الجسم: `F_MELEE_SLASH_R/L`, `F_MELEE_STAB`, `F_GRENADE_OVER/UNDER`, `F_DEATH_FRONT/BACK/HEAD`, `F_SPAWN` |
| `ingame_transitions.jpg` | 14 صفًا: انتقالات آلة الحالة (§5) |
| `ingame_match.jpg` | 4 لقطات من `game/match.tscn` الحقيقي (منظور الشخص الأول + HUD + خريطة outpost) |
| `L_sheet.jpg`, `U_sheet.jpg`, `R_sheet.jpg`, `F_sheet.jpg` | صور Blender (Cycles) لكل الـ79 مقطعًا مع صندوق بندقية في اليد |

**ما يظهر في اللقطات:** كل مقطع يختلف عن غيره ويُقرأ من الصورة: خطوة 8 اتجاهات واضحة (`FL/FR/L/R/B/BL/BR`)، انحناء منخفض (الرأس ≈ 1.0 م)، قفز/سقوط/هبوط، تلقيم كل سلاح (اليد اليسرى تنزل للحزام ثم تعود)، دورات الترباس/الرافعة/المضخة، ضربات السكين، القنبلة من فوق/تحت، الانهيار على الأرض (أمامي/خلفي/رأس)، ثم النهوض عند الظهور.

**ملاحظات جودة ظاهرة في الصور (ما زالت دون المستوى):**
- الشخصية في منظور الغير **لا تحمل مجسم سلاح**: اليدان ممسكتان على الفراغ (لا يوجد في `SoldierVisual` أي ربط لملف سلاح — أسلحة اللعبة تُعرض في منظور الشخص الأول فقط). هذا أكبر فراغ بصري الآن.
- الجري/الجري الجانبي يبدو «نطّاطًا» مع رفع رُكب عالٍ، والجري القطري (`L_SPRINT_FL/FR`) أقل إقناعًا من الأمامي.
- فئات السلاح الخمس تختلف اختلافًا بسيطًا في الجسم كله (الفرق واضح أكثر في صور Blender القريبة).
- الضربة بالسكين تبدو «مدّ يد» أكثر من قطع حاد.
- خطوة القفز/الهبوط تعمل، لكن لا يوجد مقطع «دحرجة» للهبوط من مكان مرتفع.

## 5. انتقالات آلة الحالة (من سجل `anim_capture.gd` بعد الإصلاحين)

| السيناريو | لحظة التحوّل ← المقطع المختار |
|---|---|
| idle → مشي → جري → توقف | 0.02 `L_IDLE + U_RIFLE_IDLE` ← 0.47 `L_WALK_F + U_RIFLE_MOVE` ← 1.52 `L_SPRINT_F + U_RIFLE_SPRINT` ← 2.52 `L_IDLE + U_RIFLE_IDLE` |
| مشي يمين → خلف-يسار → توقف | 0.32 `L_WALK_R + U_RIFLE_MOVE` ← 1.22 `L_WALK_BL + U_RIFLE_MOVE` ← 2.02 idle |
| وقوف → انحناء → انحناء متحرك → توقف → وقوف | 0.42 `L_CROUCH_IDLE` ← 0.92 `L_CROUCH_L + U_RIFLE_MOVE` ← 1.92 `L_CROUCH_IDLE` ← 2.22 `L_IDLE` |
| قفزة 0.9 ث | 0.02 `L_JUMP + U_RIFLE_AIR` ← 0.38 `L_FALL + U_RIFLE_AIR` ← 0.93 `L_LAND_HARD` ← 1.35 `L_IDLE` |
| قفزة قصيرة 0.5 ث | 0.02 `L_JUMP` ← 0.38 `L_FALL` ← 0.50 `L_LAND` ← 0.93 `L_IDLE` |
| إطلاق m700 / lever / shotgun | بعد 0.15 ث: 0.17 `U_BOLT_RACK` ← 0.95 idle / `U_LEVER_RACK` ← 0.75 idle / `U_SHOTGUN_PUMP` ← 0.68 idle |
| تلقيم ak47 (138 تكة) | 0.02 `U_ak47_RELOAD` ← 2.42 `U_RIFLE_IDLE` |
| تبديل سلاح (mp5، 24 تكة) | 0.02 `U_RIFLE_RAISE` ← 0.42 `U_RIFLE_IDLE` |
| سكين | 0.12 `F_MELEE_SLASH_R` ← 0.92 `L_IDLE + U_RIFLE_IDLE` |
| قنبلة فوق / تحت (pitch −0.6) | 0.12 `F_GRENADE_OVER` / `F_GRENADE_UNDER` ← 0.78 idle |
| موت → ظهور | 0.22 `F_DEATH_BACK` ← 1.82 `F_SPAWN` ← 2.82 `L_IDLE + U_RIFLE_IDLE` |

المزج بين المقاطع 0.15–0.18 ث للطبقتين L/U، و0.05–0.12 ث لمقاطع القفز/الهبوط، و0.06 ث لدخول `F`. بعد نهاية مقطع `F` تُستأنف الطبقتان من نفس الوضع الذي تجمّدتا عنده.

## 6. سلامة الطبقات — مخرجات `tests/anim_layers_check.gd`

```
bones: lower=13 upper=40 other=["ik_hand_l", "weapon_r"]
PASS lower and upper bone sets are disjoint
PASS L library (27 clips) keys only lower-body bones
PASS U library (43 clips) keys only upper-body + finger bones
F clips leave these bones at rest (reset by the game): ["Root", "ball_l", "ball_r"]
PASS F clips (9) key every L/U bone except ["Root", "ball_l", "ball_r"]
played 1161 (L, U) clip pairs at 2 times each; conflicts=0
PASS no L/U conflict: both layers played together equal each layer played alone
PASS walking picks L_WALK_F + U_RIFLE_MOVE
PASS melee starts the F_MELEE_SLASH_R full-body clip
PASS L/U players are frozen while F plays
during melee: F t=0.417 pose diff vs clip = 0.00000
PASS melee pose equals the F clip (overrides both layers)
PASS after the melee clip the L/U layers resume
PASS death starts a F_DEATH_* clip / holds the last frame / respawn plays F_SPAWN / layers resume
state-machine coverage: 68 of 79 clips selected
ANIM_LAYERS_CHECK PASS (0 failed)
```

- الطبقة L تملك 27 مقطعًا وتكتب 13 عظمة فقط؛ الطبقة U تملك 43 مقطعًا وتكتب 40 عظمة (10 جسم علوي + 30 أصابع)؛ المجموعتان منفصلتان تمامًا.
- `ik_hand_l` و`weapon_r` عظمتان غير متحركتين في أي مقطع (لا مشكلة).
- كل زوج (مقطع L × مقطع U) يُشغَّل معًا يعطي كل طبقة نفس الوضع المحلي الذي تعطيه وهي وحدها — أي لا طبقة تمسح أخرى.

## 7. المقاطع التي كانت غير مربوطة بآلة الحالة (11) — **فُعِّلت كلها في v0.3.0**

> تحديث v0.3.0 (2026-12-23): لم يبقَ أي مقطع غير مربوط. التغطية الآن 79/79 (`NOT WIRED (0)`). التفاصيل الكاملة (الشرط ← المقطع ← الملف) في `docs/ANIMATION_V3_REPORT_AR.md` §5. وما يلي هو الحالة القديمة (v0.2.2) للمرجع فقط.

| المقطع | السبب |
|---|---|
| `U_RIFLE_AIM`, `U_SHOTGUN_AIM`, `U_BOLT_AIM`, `U_LEVER_AIM`, `U_PISTOL_AIM` | `PlayerSimState` لا يحمل علم «تصويب» يصل إلى `SoldierVisual` |
| `L_TO_CROUCH`, `L_TO_STAND` | الانتقال إلى/من الانحناء يتم بمزج 0.15 ث المباشر |
| `U_SHOTGUN_RELOAD_START`, `U_SHOTGUN_RELOAD_END` | التلقيم يشغّل حلقة `U_SHOTGUN_RELOAD_SHELL` فقط |
| `F_MELEE_STAB` | آلة الحالة تبدّل بين `F_MELEE_SLASH_R` و`F_MELEE_SLASH_L` |
| `F_DEATH_HEAD` | آلة الحالة تبدّل بين `F_DEATH_BACK` و`F_DEATH_FRONT` حسب `life_gen` |

ملاحظة إضافية: عند الجري مع سرعة جانبية/خلفية تُختار `L_SPRINT_FL` أو `L_SPRINT_FR` (لا توجد سوى 3 مقاطع جري: F و FL و FR).

## 8. اختبار اللعبة الحقيقية وبناء APK

- **اللعبة الحقيقية:** شُغّل المشروع (`work/anim_audit/hotzone`) عبر شاشة افتراضية (Xvfb + Vulkan برمجي lavapipe) من القائمة الرئيسية إلى `game/match.tscn` على خريطة outpost، ولُعب 40 ثانية بمدخلات آلية (دوران + مشي + إطلاق). النتيجة: صفر أخطاء سكربت في السجل، منظور الشخص الأول والسلاح وHUD وشاشة النتائج تعمل، 1.6 إطار/ث على العارض البرمجي (بلندر كان يعمل في الخلفية على نفس الأنوية). **لم يظهر أي بوت في الإطارات المحفوظة** (الخريطة كبيرة والجولة قصيرة)، لذلك لقطات الجنود في منظور الغير هي لقطات المحرك في §4 وليست من مباراة حقيقية.
- **APK:** الـcommit `ca7c7c6` دُفع إلى `main`، وworkflow `build-apk.yml` (run `51315144324`) انتهى بنجاح وبنى الـAPK من نفس الملفات. الإصدار `apk-latest`: `HOTZONE.apk`، 429,497,017 بايت (بُني من `ca7c7c6` ثم أُعيد من `e7b4cb52` بعد إضافة هذا التقرير؛ كود اللعبة والصور نفسها في البناءين). الملف لا يكون مطابقًا بايتًا ببايت بين بناءين، لذلك الـsha256 المعتمد هو الظاهر حاليًا على صفحة الإصدار `apk-latest`.
  - ما دخل الـAPK (تحقق بفتح الملف): `assets/.godot/imported/hotzone_anims.glb-8c2d1d0b….scn` حجمه 1,546,574 بايت (نفس حجم مستورد مكتبة الـ79 مقطعًا عندنا)، `assets/game/soldier_visual.gdc` حجمه 14,070 بايت (كان 3,200 في APK سابق)، و`assets/tests/anim_layers_check.gdc` و`assets/tests/anim_capture.gdc` موجودان.
  - **لم يُثبَّت الـAPK ولم يُشغَّل على هاتف أو محاكي أندرويد** — التحقق هنا من نجاح البناء ومن محتوى الحزمة فقط.

## 9. أوامر إعادة الفحص

```
cd friend_hotzone
../tools/bin/godot --headless --path . --import
../tools/bin/godot --headless --path . -s res://tests/anims_check.gd
../tools/bin/godot --headless --path . -s res://tests/soldier_visual_check.gd
../tools/bin/godot --headless --path . -s res://tests/character_check.gd
../tools/bin/godot --headless --path . -s res://tests/anim_layers_check.gd
../tools/bin/godot --headless --path . -s res://tests/headless_match.gd

# لقطات المحرك (تحتاج شاشة/عرضًا؛ على خادم بلا شاشة: Xvfb + lavapipe)
../tools/bin/godot --path . --resolution 480x360 -s res://tests/anim_capture.gd -- --out /tmp/hz_caps
python docs/character/work/compose_sheets.py /tmp/hz_caps docs/character/work/previews

# صور Blender لكل الـ79 (يتطلب anims_work.blend من build_anims.py)
tools/bin/blender -b --python friend_hotzone/docs/character/work/preview_anims.py -- all 5
```

`anims_work.blend` و`rig_ready.blend` و`pose_dump.json` غير مرفوعة (تُولَّد بالسكربتات).

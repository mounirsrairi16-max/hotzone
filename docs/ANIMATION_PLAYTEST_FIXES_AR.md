# HOTZONE — إصلاح أخطاء الفحص العملي (ANIM-004 … ANIM-011) + دفعة أنميشن 3

تاريخ: 2026-12-23. الأساس: `main` عند `0cdea08` (بعد تقرير الفحص العملي `docs/ANIMATION_PLAYTEST_AUDIT_AR.md`).
هذا الملف هو تقرير المطوّر: ما تغيّر لكل بند من البنود الثمانية المتبقية، والأرقام التي قِستها، وما لم أستطع التحقق منه.

---

## 1. الخلاصة

| البند | الحالة | ما فعلته |
|---|---|---|
| ANIM-004 تلقيم في منظور الشخص الأول | **مُصلح ومقيس** | حركة تلقيم كاملة للسلاح في `FirstPersonView` متزامنة مع `state.reload` / `reload_ticks` |
| ANIM-005 سكين/قنبلة في منظور الشخص الأول | **مُصلح ومقيس** | السكين يظهر ويقطع (0.80 ث) والقنبلة تُرمى (إفلات 0.30 ث) مع اليد اليمنى |
| ANIM-006 اتجاه الفوهة ≠ اتجاه الرصاص | **مُصلح ومقيس** | وضع حمل جديد + «قفل الفوهة على خط التصويب» على `spine_03` (يحسب من اتجاه الفوهة الفعلي) |
| ANIM-007 لا وميض فوهة للبوتات | **مُصلح ومقيس** | وميض على عقدة `Muzzle` لسلاح الجندي، 55 مللي ثانية، للأسلحة النارية فقط |
| ANIM-008 لا ارتداد إطلاق للبوتات | **مُصلح ومقيس** | دفعة ارتداد على الجذع (0.05 راديان ≈ 2.9°) تهدأ في 0.12 ث لكل طلقة |
| ANIM-009 السلاح يختفي عند الموت/الظهور | **مُصلح ومقيس** | السلاح يبقى في اليد أثناء السقوط، ثم يُلقى على الأرض بجانب الجثة؛ ويظهر في اليد أثناء `F_SPAWN` |
| ANIM-010 لا رد فعل إصابة | **مُصلح ومقيس** | ارتجاج جذع للخلف + ميل جانبي عند حدث `hit`، يهدأ في 0.25 ث |
| ANIM-011 سلاح «عائم» بلا ذراعين | **مُصلح ومقيس رقميًا** | `assets/models/weapons/fp_arms.glb`: ذراعان بقفازين من هيكل الجندي نفسه، يُركّبان على السلاح |

كل الحسابات في هذا الملف من تشغيل فعلي في المحرك (Godot 4.8، بلا شاشة) أو من Blender — وليست تقديرات.
**لم أُنتج صورًا جديدة**: هذا الخادم بلا شاشة X ولا Vulkan برمجي (لا `Xvfb`)، لذلك لم أشغّل `playtest_capture.gd` ولا `combat_capture.gd` ولم أرَ النتيجة بالعين. التفاصيل في §4.

---

## 2. ما تغيّر، بندًا بندًا

### 2.1 ANIM-004 — تلقيم في منظور الشخص الأول

- **الملف:** `game/first_person_view.gd` (`update_view`).
- يقرأ الآن `state.reload[state.weapon_slot]` و`weapon.reload_ticks`: النسبة `p = 1 - reload / reload_ticks`.
- السلاح يهبط ويميل نحو اللاعب (`RELOAD_LOWER = (-0.05, -0.10, 0.02)`، `RELOAD_ROT = (0.30, -0.40, 0.55)`) مع نبضتين للمخزن (خروج/دخول) من `sin(p·2·TAU)`، ويعود بسلاسة (`_reload_blend`) عند `reload == 0`.
- الشوتجن (تلقيم طلقة كل 30 تكة) يستخدم نفس المنحنى لكل طلقة.
- **القياس (`tests/fpv_view_check.gd`):** أثناء التلقيم `dpos = 0.110 م` و`drot = 42.1°` (المطلوب ≥ 3 سم و≥ 10°)؛ بعد انتهائه يعود إلى `(0.2, -0.21, -0.4)` و`(0, 0, 0)` بفرق < 1 سم و< 3°.

### 2.2 ANIM-005 — السكين والقنبلة في منظور الشخص الأول

- **الملف:** `game/first_person_view.gd` (`_show_model`، `_update_arms`، `_melee_pose`، `_throw_pose`).
- عند بدء `state.melee_cooldown` (0 → 47): يظهر `knife.glb` بدل البندقية، واليد اليمنى فقط. الحركة: رفع من أسفل اليمين → قطع إلى اليسار → عودة، على مدى `MELEE_TIME = 0.80 ث` (نفس طول `F_MELEE_*`: 24 إطارًا عند 30 إطار/ث = 48 تكة عند 60 هرتز).
- عند بدء `state.throw_cooldown`: يظهر `frag_grenade.glb`؛ سحب للخلف ثم دفع للأمام، ويختفي ويُخفى عند `THROW_TIME = 0.30 ث` (نقطة إفلات `F_GRENADE_*`).
- **القياس:** السكين يزيح جذر السلاح `0.150 م` عن وضع البندقية ويعود بعدها؛ القنبلة تتحرك `> 0.15 م` للأمام وتختفي بعد 0.30 ث وتعود البندقية.

### 2.3 ANIM-006 — الفوهة على خط التصويب

جزآن:

**أ) المقاطع (`docs/character/work/hz_anim_clips.py`، `hz_anim_clips2.py` → `hotzone_anims.glb`):**
- وضع الحمل `U_*_IDLE / MOVE / AIR` أصبح «استعداد قتالي»: القبضة عند أسفل الصدر (`z = 1.205 م` بدل `1.075`) والبرميل موازٍ تقريبًا لخط النظر (`f = (0.03, -0.997, -0.08)` = 4.6° للأسفل و1.7° لليسار، بدل 18.6° للأسفل و18.4° لليسار).
- `U_*_AIM`: قلّلت الميل الجانبي من 0.05 إلى 0.03 راديان. وضعيات الجري (`SPRINT`) بقيت كما هي.
- **إصلاح تبعي لازم:** `_reload_left_wrist` كانت تستخدم نقاطًا مطلقة (المخزن/المقبض الأمامي/الزناد) مضبوطة على وضع الخصر القديم؛ صارت نقاطًا في إطار السلاح (`W.point(...)`) حتى تتبع السلاح بعد رفعه.
- **إصلاح تبعي ثانٍ (من الدفعة السابقة):** `verify_anims.py` كان يفشل في `F_GRENADE_OVER` (-0.042 م) و`F_GRENADE_UNDER` (-0.038 م): أخمص القدم اليمنى يغوص تحت الأرض عند رفع الكعب. صار الكعب يرتفع أكثر (`0.165·h` بدل `0.075·h`، وميل القدم يتناسب مع الرفع). النتيجة: `ground_min = -0.002` و`-0.000`.

**ب) `game/soldier_visual.gd` (`_apply_upper_tilt`):**
- بعد أن تتقدم الطبقات الثلاث، يُدوَّر `spine_03` (ومعه الذراعان والسلاح والرأس) بحيث يصبح اتجاه الفوهة **الفعلي** (محسوب من عظمة `hand_r` ومن `_grip_x`) مطابقًا لخط التصويب `(0, sin(pitch), cos(pitch))` في فضاء الهيكل.
- السبب: أقصر قوس دوران بين اتجاه الفوهة الحالية والهدف؛ لذلك يُعوّض تلقائيًا انحناء الجذع في مقاطع المشي/الانحناء/الهبوط (الطبقة L) وكذلك انحراف وضع حمل السلاح.
- الوزن: 1.0 عند التصويب أو الإطلاق (`_fire_recent`) أو المشي؛ 0.5 عند الوقوف/الانحناء (يُبقي انحناءة `L_CROUCH_IDLE` ووضع الاستعداد)؛ 0 عند الجري (يُبقي حمل `U_*_SPRINT` كما صُمّم؛ لا إطلاق أثناء الجري أصلًا).
- زاوية النظر محدودة بـ`AIM_PITCH_LIMIT = 0.75` راديان (43°).
- **القياس (`tests/soldier_visual_check.gd`، خطأ الزاوية بين الفوهة واتجاه الطيران بالدرجات):**

| الحالة | قبل (تقرير الفحص) | الآن |
|---|---|---|
| وقوف `U_RIFLE_IDLE`، نظر 0° | — (المتوسط 30.6° في `U_RIFLE_MOVE` قبل التعديل) | **0.0°** (بنصف الوزن: 3.0°) |
| مشي `U_RIFLE_MOVE`، نظر +8.6° | 30.6° متوسط | **0.0°** |
| تصويب + مشي `U_RIFLE_AIM`، نظر +23° | 13.4° متوسط | **0.0°** |
| تصويب + انحناء + مشي (قياس إضافي) | — | **0.0°** |

(الهدف الذي وضعه الفحص: متوسط < 8° تصويبًا و< 12° مشيًا.)

### 2.4 ANIM-007 — وميض فوهة البوتات

- **الملفات:** `game/soldier_visual.gd` (`flash()`، `_ensure_flash()`، `flash_shown()`، و`_process`)، `game/match.gd` (فرع `"fire"` لغير اللاعب المحلي).
- مستطيل `QuadMesh` (0.42 م) بمادة غير مُظلَّلة + `billboard` + `no_depth_test`، يُضاف كابن لعقدة `Muzzle` في مجسم السلاح الظاهر، ويُظهر 55 مللي ثانية (`FLASH_TIME_MS`) مع دوران/حجم عشوائي.
- يُنادى فقط للأسلحة النارية (`Weapons.by_id(wid)` وليس `melee` ولا `frag_grenade`).
- **القياس:** `flash_shown() = true` بعد النداء، والأب هو عقدة `Muzzle`، وبعد 80 مللي ثانية `false`.

### 2.5 ANIM-008 — ارتداد الإطلاق في منظور الغير

- **الملف:** `game/soldier_visual.gd` (`_tr_fire` → `_recoil = 1.0`، `upper_tilt()`).
- كل حدث إطلاق لسلاح ناري يرفع خط التصويب 0.05 راديان (≈ 2.9°) ويُخفَّض خطيًا خلال `RECOIL_TIME = 0.12 ث`؛ الرشقات المتتابعة تعيد الشدّة إلى 1 مع كل طلقة (اهتزاز متجدد). السكين والقنبلة لا تُحدثان ارتدادًا (`WEAPON_CLASS.has(id)`).
- **القياس:** قبل الطلقة `0.000`، بعد تكة واحدة `0.050` راديان، وبعد 0.25 ث `0.0`.

### 2.6 ANIM-009 — السلاح عند الموت والظهور

- **الملف:** `game/soldier_visual.gd` (`_update_weapon`، `_drop_weapon`، `_clear_dropped`، `dropped_position`).
- أثناء `F_DEATH_*`: يبقى السلاح في اليد طوال السقوط. عندما تهبط اليد تحت `DROP_HAND_Y = 0.42 م` (بعد 0.15 ث من بدء المقطع) يُخفى سلاح اليد وتُوضع نسخة منه على الأرض مسطحة (ميل 90° حول محوره + دوران أفقي) عند موضع اليد، وتبقى حتى إعادة الظهور.
- أثناء `F_SPAWN`: السلاح في اليد اليمنى من أول المقطع.
- **القياس:** عند 0.3 ث من الموت: `weapon_in_hand = ak47` و`hand_y = 0.792`؛ عند 1.3 ث: `dropped = true`، السلاح في اليد مخفي، السلاح المُلقى عند `y = 0.045`؛ عند الظهور: `full = true` و`clip = F_SPAWN` و`weapon = ak47` والسلاح ظاهر في اليد.

### 2.7 ANIM-010 — رد فعل الإصابة

- **الملفات:** `game/soldier_visual.gd` (`on_hit(from_dir)`، `upper_tilt()`)، `game/match.gd` (فرع `"hit"`).
- `match.gd` يحسب اتجاه الطلقة (من المهاجم إلى الهدف) ويمرّره للضحية الظاهرة؛ الميل = للخلف 0.045 راديان + جانبًا 0.075 راديان بحسب جهة وصول الطلقة، ويهدأ في `FLINCH_TIME = 0.25 ث`.
- **القياس:** بعد `on_hit((1,0,0))` → `tilt = (-0.045, 0.075)`؛ بعد 0.35 ث → `0.0`.

### 2.8 ANIM-011 — ذراعا منظور الشخص الأول

- **أداة جديدة:** `docs/character/work/build_fp_arms.py` (Blender) → `assets/models/weapons/fp_arms.glb` (409 كيلوبايت، عقدتان: `ArmR`، `ArmL`، 3 مواد: قفاز أسود، قماش زيتوني، جلد).
- الطريقة: يُفتح `rig_ready.blend`، تُوضع الذراعان بنفس إطارات القبض التي تستخدمها المقاطع (`GRIP_R` عند أصل السلاح و`GRIP_L` على بعد 0.235 م أمامه و0.04 م أعلى)، ثم يُؤخذ من مجسم الجندي نفسه (سكين مُطبَّق) جزء **الساعد + الكف + الأصابع** فقط لكل جهة (2235 و2269 رأسًا)، ويُحوَّل إلى فضاء السلاح المحلي (البرميل −Z، الأعلى +Y، يمين الرامي +X)، وأصل كل عقدة عند قبضتها.
- في اللعبة (`game/first_person_view.gd`): تُوضع `ArmR` عند أصل السلاح (`(0,0,0)`؛ وللسكين `(0,0,0.05)` وللقنبلة `(0,-0.03,0.03)`) و`ArmL` عند `(0, 0.04, -along)` حيث `along` حسب السلاح: 0.235 للبندقيات، 0.30 للشوتجن، 0.25 لـ m700، 0.24 لـ lever، 0.0 للمسدس m1911 (مع إزاحة صغيرة للكف الأيسر).
- **القياس:** `arms_loaded() = true`، الذراعان ظاهرتان مع البندقية، اليد اليسرى على `(0, 0.04, -0.235)` مع AK-47، واليمنى عند القبض؛ عند السكين/القنبلة اليد اليمنى فقط؛ عند m1911 تنتقل اليسرى إلى قبضته.
- **ملاحظة صدق:** جودة الشكل (هل الذراعان تبدوان طبيعيتين في الإطار؟) لم أرها بعيني — لا عرض في هذا الخادم. راجعها أنت بلقطة FPV.

---

## 3. الفحوص التي أجريتها

| الفحص | الأمر | النتيجة |
|---|---|---|
| بناء المقاطع | `tools/bin/blender -b --python docs/character/work/build_anims.py -- <out.glb>` | 79 مقطعًا، 2864 إطارًا، 28 عظمة محدودة (لا زيادة عن الدفعة 2)، GLB 9,802,496 بايت |
| تدقيق المقاطع (Blender) | `verify_anims.py` | **`VERIFY_SUMMARY clips=79 fails=0`** (كان `fails=2` قبل إصلاح أخمص القدم في القنابل) |
| `tests/anims_check.gd` | `godot --headless --path . -s res://tests/anims_check.gd` | `ANIMS_CHECK PASS (0 failed)` |
| `tests/character_check.gd` | نفس النمط | `CHARACTER_CHECK PASS (12 checks, 0 failed)` |
| `tests/soldier_visual_check.gd` | نفس النمط | `SOLDIER_VISUAL_CHECK PASS` (29 فحصًا: 17 قديمًا + 12 جديدًا) |
| `tests/anim_layers_check.gd` | نفس النمط | `ANIM_LAYERS_CHECK PASS (0 failed)` — تغطية 79/79، `NOT WIRED (0)` |
| `tests/fpv_view_check.gd` (جديد) | نفس النمط | `FPV_VIEW_CHECK PASS` (19 فحصًا) |
| `tests/headless_match.gd` | نفس النمط | `HEADLESS_CHECK PASS` — `HEADLESS_MATCH_OK ticks=1380` |
| `tests/headless_scene.gd -- --touch` | نفس النمط | `SCENE_CHECK PASS` (المشهد الحقيقي `match.tscn`: إطلاق/تصويب/قنابل/سكاكين البوتات تعمل بلا أخطاء سكربت) |
| استيراد Godot | `godot --headless --path . --import` | exit 0 (استورد `fp_arms.glb` وصور الذراعين) |

**ملفات تغيّرت:**

- `assets/models/characters/hotzone_anims.glb` (أُعيد بناؤه؛ md5 `1f2715585002381928e382b4c7ac51b0`، 9,802,496 بايت)
- `assets/models/weapons/fp_arms.glb` + `fp_arms.glb.import` + الصور المستخرجة `fp_arms_hz_*.jpg|png` + `.import`
- `game/first_person_view.gd`، `game/soldier_visual.gd`، `game/match.gd`
- `docs/character/work/hz_anim_clips.py`، `hz_anim_clips2.py`، `anims_report.json`، `build_fp_arms.py` (جديد)
- `tests/soldier_visual_check.gd`، `tests/fpv_view_check.gd` (جديد)

---

## 4. ما لم أتحقق منه (اقرأه قبل الدمج)

1. **لا صور ولا لعب على الشاشة:** لا `Xvfb` ولا Vulkan برمجي في هذا الخادم، لذلك **لم أشغّل** `tests/playtest_capture.gd` ولا `tests/combat_capture.gd` ولم أرَ أي إطار من اللعبة. كل الأرقام أعلاه من فحوص بلا شاشة على نفس كود اللعبة (نفس `SoldierVisual` و`FirstPersonView` و`Match`).
2. **صور `docs/character/work/previews/` قديمة:** صور `U_sheet.jpg` و`ingame_U.jpg` و`ingame_L_*.jpg` وغيرها من الدفعة 2؛ وضع حمل `U_*_IDLE/MOVE/AIR` تغيّر (صار عند أسفل الصدر)، وصور `F_sheet.jpg` لا تعكس رفع الكعب الجديد في `F_GRENADE_*`. إعادة توليد صور Blender تحتاج عرضًا أيضًا، فتركتها لك.
3. **ذراعا FPV:** لم أرهما على الشاشة (انظر §2.8). المخاطر المحتملة: طرف الساعد المقطوع قد يظهر عند حافة الشاشة، وتقاطع بسيط للكف الأيسر مع المخزن في AK-47. الإصلاح سهل في `_update_arms` (ثوابت `along/up`).
4. **قفل الفوهة على خط التصويب:** يضمن تطابق الاتجاه رقميًا، لكنه يدوّر `spine_03`؛ في الانحناء يكون الدوران كبيرًا (نحو 20° في وضع الانحناء والحمل، وأكثر عند التصويب). راقب هل يبدو الجذع العلوي مرفوعًا أكثر من اللازم أثناء `aiming` في الانحناء.
5. **لم يُبنَ APK جديد هنا** (الـworkflow سيبنيه بعد الدفع).

**كيف تعيد الفحص بسرعة (على جهاز فيه شاشة):**

```
G=../../../tools/godot/godot
$G --headless --path . -s res://tests/fpv_view_check.gd
$G --headless --path . -s res://tests/soldier_visual_check.gd
$G --path . --display-driver x11 --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy \
   --resolution 640x480 -s res://tests/playtest_capture.gd -- --out /tmp/hz_play --mode fpv --seed 11
$G --path . --display-driver x11 --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy \
   --resolution 640x480 -s res://tests/playtest_capture.gd -- --out /tmp/hz_play --mode tpp --seed 11 --secs 170
```

المتوقع في اللوغ الآن: `FPV_RELOAD delta ≥ 0.03` (كان 0.0005)، و`TPP_SUMMARY` بمتوسط `barrel_vs_aim` قريب من 0° أثناء التصويب والمشي (كان 27.3°)، وظهور وميض في لقطات إطلاق البوتات.

---

## 5. أوامر إعادة البناء من الصفر

```
# 1) الهيكل (مرة واحدة؛ يحتاج backup/hotzone_soldier_orig.glb)
tools/bin/blender -b --python friend_hotzone/docs/character/work/prepare_rig.py -- backup/hotzone_soldier_orig.glb /tmp/rig_ready.glb
# 2) المقاطع (79) → GLB
tools/bin/blender -b --python friend_hotzone/docs/character/work/build_anims.py -- /tmp/out.glb
cp /tmp/out.glb friend_hotzone/assets/models/characters/hotzone_anims.glb
tools/bin/blender -b --python friend_hotzone/docs/character/work/verify_anims.py
# 3) ذراعا منظور الشخص الأول
tools/bin/blender -b --python friend_hotzone/docs/character/work/build_fp_arms.py -- friend_hotzone/assets/models/weapons/fp_arms.glb
# 4) استيراد Godot + الفحوص (من مجلد friend_hotzone)
../tools/bin/godot --headless --path . --import
../tools/bin/godot --headless --path . -s res://tests/soldier_visual_check.gd
../tools/bin/godot --headless --path . -s res://tests/fpv_view_check.gd
```

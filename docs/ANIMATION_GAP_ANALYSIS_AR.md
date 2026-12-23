# تحليل فجوة الأنميشن في HOTZONE — تحليل من الكود + مقارنة مع مرجع قوي

تاريخ: 2026-12-23. كل الأسماء والتوقيتات هنا مستخرجة من كود اللعبة الفعلي (`game/`, `sim/`, `data/weapons/`)، لا تقديرات.

---

## 1. لماذا كانت اللعبة «كارثية» في الأنميشن حتى الآن؟ (الأسباب الجذرية)

| # | السبب | الدليل من الكود |
|---|---|---|
| 1 | **مكتبة الأنميشن لم تكن مربوطة باللعبة أصلًا.** الـ20 مقطعًا التي صُنعت سابقًا (`hotzone_anims.glb`) لم يقرأها أي سكربت. | `game/soldier_visual.gd` القديم: يحرّك 18 عظمة برمجيًا فقط (وقوف/مشي بتردد واحد/انحناء ثابت). لا `AnimationPlayer` ولا `AnimationTree` في المشروع. |
| 2 | **التغطية كانت 20 من 88 مقطعًا:** الطبقة السفلى جزئية (اتجاه أمامي فقط)، والطبقة العليا لفئة RIFLE فقط. | لا وجود لـ SHOTGUN / BOLT / LEVER / PISTOL، ولا للاتجاهات الجانبية/الخلفية، ولا للقفز/الهبوط الصلب، ولا للسكين/القنبلة/الموت. |
| 3 | **منظور الشخص الأول بلا ذراعين ولا جسم.** لا يوجد أي أنميشن لليدين أو السلاح في الـ FPV. | `game/first_person_view.gd`: الكاميرا + السلاح فقط. الحركة كلها إزاحة جيبية للسلاح (`VIEWMODEL_POS`, `_bob_t`, `_kick`, `_sway`) + `on_fire` يحرّك السلاح للخلف. لا ذراعين. |
| 4 | **أجزاء السلاح غير قابلة للتحريك حاليًا.** كل ملف سلاح = عقدة شبكة واحدة + `Muzzle` فقط. | فحص `assets/models/weapons/*.glb`: `nodes = [Muzzle, Weapon_<id>]`، `anims = 0`. لا عقد/عظام للمخزن، الترباس، المضخة، الرافعة، الزناد، المطرقة، السكين، دبوس القنبلة. تحريك جزء من شبكة واحدة مستحيل بدون تقسيمها وإضافة عظام. |
| 5 | **الميت كان يُخفى.** لا أنميشن موت. | القديم: `visible = curr.alive`. |
| 6 | **لا رد فعل إصابة ولا إضافي للتصويب/الارتداد.** | القديم: لا `A_HIT_*` ولا `A_FIRE_*` ولا ميل رأسي للجسم حسب `pitch`. |

الخلاصة: المشكلة الأولى لم تكن جودة المقاطع فقط، بل أن **المقاطع لم تكن تعمل في اللعبة**. أُصلح ذلك في هذه الدفعة (القسم 4).

---

## 2. مقارنة مع مرجع قوي: Call of Duty: Mobile / Modern Warfare (2019)

لا توجد قائمة مقاطع رسمية منشورة من Infinity Ward/TiMi؛ ما يلي من مصادرهم وتصريحاتهم:

- **منظور أول لكل سلاح (يدوي بالكامل، لا موكاب):** idle نشط، حركة/تمايل، رفع/إنزال، تصويب ADS، إطلاق مع ارتداد لكل سلاح، تلقيم تكتيكي وتلقيم فارغ (مع إدخال طلقة/سحب ترباس)، فحص السلاح (inspect أُضيف لاحقًا). التلقيم أثناء التصويب يُبقي السلاح على الهدف.
  - المصادر: [Activision – Initial Intel](https://blog.activision.com/call-of-duty/2019-07/Modern-Warfare-Initial-Intel-Detailing-Advancements-in-Animation-and-Authenticity)، [PC Gamer – IW animator AMA](https://www.pcgamer.com/informative-infinity-ward-animator-talks-fps-design-animations)، [GamesRadar](https://www.gamesradar.com/call-of-duty-modern-warfare-animation-director-details-the-reboots-slick-gun-animations)، [Dexerto – reload/active idle](https://www.dexerto.com/call-of-duty/new-details-modern-warfare-weapons-new-reload-active-idle-770466/).
- **منظور ثالث (CoD Mobile طور Battle Royale فيه TPP حقيقي):** idle + مشي/هرولة 8 اتجاهات (blend space)، جري أمامي، انحناء 8 اتجاهات، قفز → سقوط → هبوط، انتقالات، انحناء/وقوف. فوقها **Aim Offset** (yaw ±90°، pitch ±90°، 5–9 أوضاع) والرأس يقود الجسم. المصادر: [Activision – CoD Mobile BR](https://www.callofduty.com/call-of-duty/2019-05/Call-of-Duty-Mobile-Further-Intel-A-First-Look-into-Call-of-Duty-Mobiles-Battle-Royale-Mode)، [Epic – Aim Offset](https://dev.epicgames.com/documentation/unreal-engine/aim-offset-in-unreal-engine)، [Epic – Locomotion Blending](https://dev.epicgames.com/documentation/unreal-engine/locomotion-based-blending-in-unreal-engine).
- **حركات جسم كاملة:** سكين (قطع يمين/يسار + طعنة)، قنبلة (فوق الرأس + من الأسفل)، موت أمامي/خلفي/رأس ثم ragdoll، ظهور/نهوض. المصادر: [Epic – Animation Content Examples](https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-content-examples)، [Activision – MW2K19 ميكانيكا](https://blog.activision.com/call-of-duty/2019-08/Modern-Warfare-Multiplayer-First-Look-New-Gameplay-Mechanics).
- **ردود فعل الإصابة:** نظامان منفصلان: ارتجاج عظمي للجسم عند الإصابة، وaim punch/weapon flinch للكاميرا/السلاح. المصدر: [Dexerto – flinch BOCW](https://www.dexerto.com/call-of-duty/black-ops-cold-war-dev-reveals-major-changes-to-flinch-in-multiplayer-1418782).

### ماذا يجعل أنميشنهم «واقعيًا»؟ (نقاط قابلة للتطبيق عندنا)

| المبدأ عند المرجع | تطبيقه في HOTZONE |
|---|---|
| أسلوب hand-keyed بإيقاع مضبوط لكل سلاح (وزن و«stiffness» حسب الفئة) | المقاطع مولّدة بإيقاع لكل فئة: RIFLE / SHOTGUN / BOLT / LEVER / PISTOL؛ توقيتات التلقيم/الرفع من `data/weapons/*.tres` بالضبط. |
| Idle نشط لا تمايل جيبي فقط | `U_*_IDLE` فيه تنفّس + اهتزاز عضلي صغير غير دوري جزئيًا + رأس؛ `L_IDLE` فيه انزياح وزن. |
| Edge: حركة التلقيم تُظهر خروج المخزن ودخوله فعليًا | `U_<سلاح>_RELOAD`: نقاط يد على المخزن ← الحزام ← المخزن ← دفع للتثبيت. (تحريك قطعة المخزن نفسها يحتاج عظام الأجزاء — القسم 5.) |
| Foot planting / عدم انزلاق | سرعات المقاطع تطابق `movement_config.gd` (4.2 / 6.2 / 2.2)؛ سرعة التشغيل تُضبط نسبةً للسرعة الفعلية؛ خطوات IK مثبتة على الأرض. |
| سلاح مختلف حسب الفئة (ترباس/رافعة/مضخة/مسدس) | `U_BOLT_RACK`, `U_LEVER_RACK`, `U_SHOTGUN_PUMP`, ومقاطع فئة لكل سلاح. |
| TPP و FP متطابقان في الاتجاه (نفس الـ yaw/pitch) | TPP يقرأ `state.velocity/yaw/sprinting/stance/reload/switch/melee/throw` من المحاكاة مباشرة. |
| موت authored ثم ragdoll | `F_DEATH_*` (انهيار authored 1.5 ث) — الثانية (ragdoll) غير موجودة (Jolt + RigidBody مطلوب لاحقًا). |

---

## 3. خريطة الكود → الأنميشن المطلوب (كل حالة في المحاكاة)

مصادر الحالة: `sim/player_sim_state.gd` (`Move`, `Stance`, `sprinting`, `weapon_slot`, `switch_ticks`, `reload[]`, `melee_cooldown`, `throw_cooldown`, `action_seq`, `alive`, `life_gen`)، `sim/weapon_sim.gd`، `data/weapons/*.tres`.

| حالة/حدث في الكود | الحقل الكاشف | مقطع TPP | مقطع FP (لاحقًا) | الحالة الآن |
|---|---|---|---|---|
| وقوف ساكن | `move_state=GROUND`, `speed<0.6`, `stance=STAND` | `L_IDLE` + `U_<C>_IDLE` | `FP_IDLE` | ✅ مربوط |
| حركة 8 اتجاهات | `velocity` محوّل بـ `yaw` | `L_WALK_{F,FL,L,BL,B,BR,R,FR}` | `FP_MOVE` | ✅ مربوط |
| جري | `sprinting=true` | `L_SPRINT_{F,FL,FR}` | `FP_SPRINT` | ✅ مربوط |
| انحناء ساكن/متحرك 8 اتجاهات | `stance=CROUCH` | `L_CROUCH_IDLE`, `L_CROUCH_*` | `FP_IDLE` منخفض | ✅ مربوط |
| قفز | `move_state=AIR`, `velocity.y>1.2` | `L_JUMP` → `L_FALL` + `U_<C>_AIR` | `FP_AIR` | ✅ مربوط |
| سقوط | `move_state=AIR` | `L_FALL` + `U_<C>_AIR` | `FP_AIR` | ✅ مربوط |
| هبوط | انتقال AIR→GROUND | `L_LAND` / `L_LAND_HARD` (>0.75 ث) | `FP_LAND` | ✅ مربوط |
| تبديل سلاح | `switch_ticks>0` | `U_<C>_RAISE` | `FP_RAISE_<C>` | ✅ مربوط |
| إطلاق | `action_seq` يزيد | `U_BOLT_RACK` / `U_LEVER_RACK` / `U_SHOTGUN_PUMP` (بعد الطلقة) + قذف/ارتداد | `FP_FIRE_<C>` + وميض | جزئي (لا ارتداد TPP بعد) |
| تلقيم | `reload[slot]>0` | `U_ak47_RELOAD`, `U_mp5_RELOAD`, `U_m14_RELOAD`, `U_suomi_RELOAD`, `U_m700_RELOAD`, `U_lever_RELOAD`, `U_m1911_RELOAD`, `U_SHOTGUN_RELOAD_SHELL` (حلقة، 30 تكة لكل طلقة) | `FP_RELOAD_<سلاح>` | ✅ مربوط (T)، ⛔ FP |
| ضربة سكين | `melee_cooldown: 0→48` | `F_MELEE_SLASH_R/L` | `FP_MELEE` | ✅ مربوط |
| رمي قنبلة | `throw_cooldown: 0→…` | `F_GRENADE_OVER` / `F_GRENADE_UNDER` (pitch<−20°) | `FP_GRENADE` | ✅ مربوط |
| موت | `alive=false` | `F_DEATH_BACK` / `F_DEATH_FRONT` | — | ✅ مربوط |
| إعادة ظهور | `life_gen` يزيد / `alive=true` | `F_SPAWN` | — | ✅ مربوط |
| تصويب رأسي (pitch) | `state.pitch` | `A_AIM_UP_30/60`, `A_AIM_DOWN_30/60` (إضافية) | — | ⛔ لم تُصنع |
| ارتداد إطلاق (TPP) | `recoil`/`action_seq` | `A_FIRE_<C>` (إضافية، 6–8 إطارات) | `FP_FIRE_<C>` | ⛔ لم تُصنع |
| رد فعل إصابة | `health`/`shield` ينقص | `A_HIT_FRONT` / `A_HIT_BACK` | flinch الكاميرا | ⛔ لم تُصنع |
| دوران في المكان | `yaw` يتغير بلا سرعة | `L_TURN_L90/R90/180` (اختياري) | — | ⛔ اختياري |

> `<C>` = فئة السلاح: `RIFLE` (ak47, mp5, m14, suomi), `SHOTGUN`, `BOLT` (m700), `LEVER`, `PISTOL` (m1911). من `WEAPON_CLASS` في `game/soldier_visual.gd`.

---

## 4. ما نُفِّذ في هذه الدفعة (2026-12-23)

### 4.1 مقاطع جديدة — المجموع 79 مقطعًا (كان 20)

| المجموعة | العدد | المقاطع |
|---|---|---|
| L اتجاهات وحركة | 17 | `L_WALK_FL/FR/L/R/B/BL/BR` (22 إط)، `L_SPRINT_FL/FR` (18)، `L_CROUCH_FL/FR/L/R/B/BL/BR` (20)، `L_LAND_HARD` (20) |
| U فئات جديدة (4 فئات × 6) | 24 | `U_{SHOTGUN,BOLT,LEVER,PISTOL}_{IDLE,MOVE,SPRINT,AIM,AIR,RAISE}` |
| U دورات سلاح | 3 | `U_BOLT_RACK` (24)، `U_LEVER_RACK` (18)، `U_SHOTGUN_PUMP` (16) |
| U تلقيم | 6 | `U_m700_RELOAD` (90)، `U_lever_RELOAD` (105)، `U_m1911_RELOAD` (45)، `U_SHOTGUN_RELOAD_START` (8) / `_SHELL` (15، حلقة) / `_END` (8) |
| F حركات كاملة | 9 | `F_MELEE_SLASH_R`, `F_MELEE_SLASH_L`, `F_MELEE_STAB`, `F_GRENADE_OVER`, `F_GRENADE_UNDER`, `F_DEATH_FRONT`, `F_DEATH_BACK`, `F_DEATH_HEAD`, `F_SPAWN` |

- التوليد: `docs/character/work/hz_anim_clips2.py` (كل الاتجاهات من نفس دورة القدم مثبتة على الأرض ومُدارة بزاوية الحركة؛ IK تحليلي للرجلين والذراعين؛ الأصابع).
- **أسماء مهمة:** Godot يحذف لاحقة `_CYCLE` عند الاستيراد (صارت `U_BOLT`)، لذلك سمّيت المقاطع `U_BOLT_RACK` و`U_LEVER_RACK`.
- الفحص: `verify_anims.py` — **79 مقطعًا، 0 فشل** (اختراق الأرض، حلقات مغلقة، Root=0، الرأس 1.62/1.05، قبضة اليد اليسرى). `tests/anims_check.gd` — **PASS** (79 مقطعًا، الأطوال، الطبقات L/U/F).

### 4.2 الربط الفعلي في اللعبة — `game/soldier_visual.gd` (أُعيدت كتابته)

- يُحمّل `hotzone_anims.glb` كمكتبة، ومنها **3 كتب مفلترة**: L (عظام السفلى فقط)، U (عظام العلى فقط)، F (كل العظام). السبب: مُصدِّر glTF يكتب كل الـ55 عظمة في كل مقطع بمفاتيح ثابتة؛ بدون الفلترة كانت مفاتيح U الثابتة تمسح حركة L (كان هذا سبب بقاء الجسم ساكنًا).
- طبقة L: idle / 8 اتجاهات / جري / انحناء / قفز → سقوط → هبوط (عادي/صلب) حسب سرعة اللاعب واتجاهها بالنسبة إلى `yaw`، مع `speed_scale` يطابق السرعة الفعلية.
- طبقة U: فئة السلاح من `state.weapon()`؛ idle/move/sprint/air، `RAISE` أثناء `switch_ticks`، مقطع التلقيم أثناء `reload[]` (حلقة للشوتجن)، و`RACK`/`PUMP` عند الطلاق الأول بعد كل إطلاق.
- طبقة F: سكين (تبديل يمين/يسار)، قنبلة (فوق/أسفل حسب `pitch`)، موت (أمامي/خلفي بحسب `life_gen`)، ظهور.
- الميت يبقى مرئيًا ويُعرض انهياره (بدل الإخفاء).
- اختبار `tests/soldier_visual_check.gd` محدّث: idle يمسك السلاح، انحناء يخفض الرأس إلى 0.99 م (يدخل في صندوق إصابة 1.05 م)، المشي يبدّل الرجلين، الموت يمدّ الجسم على الأرض، إعادة الظهور تنهض. **PASS**.
- اختبارات: `ANIMS_CHECK PASS`, `SOLDIER_VISUAL_CHECK PASS`, `CHARACTER_CHECK PASS`, `HEADLESS_CHECK PASS`.

---

### 4.3 تحديث v0.3.0 (2026-12-23)

- **مجسمات الأسلحة في منظور الشخص الثالث:** أُضيفت في `game/soldier_visual.gd` (10 مجسمات، مربوطة بيد `hand_r`، والسكين/القنبلة في مقاطعهما). لم تبقَ فجوة «الشخصية بلا سلاح».
- **الـ11 مقطعًا غير المربوطة:** فُعِّلت كلها (aim، `L_TO_CROUCH/STAND`، `U_SHOTGUN_RELOAD_START/END`، `F_MELEE_STAB`، `F_DEATH_HEAD`) — التغطية 79/79. التفاصيل في `docs/ANIMATION_V3_REPORT_AR.md`.
- **الجري والقطري والسكين والقنابل:** معاملات جديدة وإعادة كتابة مقاطع السكين/القنابل (§ في تقرير v0.3.0).
- اختبار مباراة حقيقية مع لقطات قتال: `tests/combat_capture.gd` (PASS).

---

## 5. الفجوة المتبقية (ما زال ناقصًا) والخطة

| # | الناقص | لماذا مهم | ما يلزم | من يعمل |
|---|---|---|---|---|
| 1 | **أنميشن أجزاء السلاح** (مخزن، ترباس/مزلاق، مضخة، رافعة، زناد، سكين، قنبلة) | بدونها التلقيم/الدورة تبدو كأن السلاح «كتلة واحدة». | كل GLB سلاح شبكة واحدة بعقدة واحدة. يجب في بلندر: فصل الأجزاء (mag, bolt/slide, pump, lever, trigger) + عظام/عقد لكل جزء + إعادة تصدير. ثم نصنع مقاطع الأجزاء بمزامنة `mag_out/mag_in/bolt` مع مقاطع U. | الصديق (الأسلحة) ثم أنا (المقاطع) |
| 2 | **منظور الشخص الأول (ذراعان + سلاح)** — ~25 مقطع `FP_*` | أهم فراغ بصري في اللعبة اليوم؛ اللاعب المحلي يرى سلاحًا عائمًا فقط. | نموذج ذراعين من هيكل الجندي + نقاط ربط على السلاح (`grip_r`, `grip_l`, `muzzle`, `sight`)، ثم: idle/move/sprint/ADS/fire/reload (8)/raise/melee/grenade. | أنا (بعد نقاط الربط) + الصديق |
| 3 | **إضافية Additive:** `A_AIM_UP/DOWN_30/60`, `A_FIRE_*`, `A_HIT_FRONT/BACK` | ميل الجسم مع النظر أعلى/أسفل، ركل الإطلاق، رد فعل الإصابة في TPP. | 11 مقطعًا + ربط في `soldier_visual.gd` (ضرب الدوران على العظام بعد تشغيل الطبقات). ملاحظة: Godot Add2 يحتاج مفاتيح «فرق عن الوضع الأساسي»، لذلك الأفضل تطبيقها كإضافات كود أو تصديرها بدلتا فقط. | أنا |
| 4 | **الهبوط من ارتفاعات أكبر + الرول** `F_LAND_ROLL` | سقوط من أسطح عالية. | غير مرتبط بحالة (لا كود حاليًا). | لاحقًا |
| 5 | **الدوران في المكان** `L_TURN_L90/R90/180` | يمنع انزلاق القدم عند الاستدارة بلا حركة. | الحالة: `yaw` يتغير و`speed≈0`. | أنا (اختياري) |
| 6 | **فحص السلاح** `F_INSPECT_<C>` | تجميلي (CoD أضافته لاحقًا). | زر جديد. | اختياري |
| 7 | **Ragdoll بعد الموت** | إسقاط طبيعي فوق الأرض/المنحدرات. | `Ragdoll` (Jolt) + تحويل pose بعد `F_DEATH_*`. | الصديق/لاحقًا |

**مُنجز (كان في القائمة):** مزامنة صوت الخطوات — `_step_stride` في `game/match.gd` مربوطة بإيقاع القدم في المقاطع: مشي 1.54 م (22 إطارًا عند 4.2 م/ث)، جري 1.86 م (18 عند 6.2)، انحناء 0.73 م (20 عند 2.2). كل مقاطع الاتجاهات الجديدة تحفظ نفس عدد الإطارات، فلا تحتاج تغييرًا.

**الترتيب المقترح:** (1) نقاط ربط + ذراعان FP (أكبر أثر) ← (3) الإضافية (pitch/إصابة/ارتداد) ← (1) عظام أجزاء السلاح ومقاطعها ← (5) الدوران.

---

## 6. أوامر إعادة التوليد والفحص

من جذر المستودع (المجلد الذي فيه `friend_hotzone/` و`tools/`):

```
tools/bin/blender -b --python friend_hotzone/docs/character/work/build_anims.py -- /tmp/out.glb
tools/bin/blender -b --python friend_hotzone/docs/character/work/verify_anims.py
cp /tmp/out.glb friend_hotzone/assets/models/characters/hotzone_anims.glb
cd friend_hotzone && ../tools/bin/godot --headless --path . --import
../tools/bin/godot --headless --path . -s res://tests/anims_check.gd
../tools/bin/godot --headless --path . -s res://tests/soldier_visual_check.gd
../tools/bin/godot --headless --path . -s res://tests/character_check.gd
../tools/bin/godot --headless --path . -s res://tests/headless_match.gd
```

ملاحظات:
- `build_anims.py` يكتب `anims_work.blend` و`anims_report.json` في `docs/character/work/` (30 ثانية تقريبًا). `anims_work.blend` (46 MB) غير مرفوع في المستودع؛ يتولّد من الأمر أعلاه، و`verify_anims.py` و`preview_anims.py` يقرآنه.
- `preview_anims.py` يرسم صفائح Blender `previews/<L|U|R|F>_sheet.jpg` لكل الـ79 مقطعًا (27+30+13+9). لقطات المحرك (Godot) تُصنع بـ `tests/anim_capture.gd` ثم `compose_sheets.py` ← `previews/ingame_*.jpg`، وفحص الطبقات بـ `tests/anim_layers_check.gd`. التفاصيل في `docs/ANIMATION_VISUAL_QA_AR.md`.
- `hz_anim_core.py` و`verify_anims.py` فيهما مساران: بلندر 4.5 (`action.fcurves`) وبلندر 5.x (إجراءات طبقية slotted actions). لا تحذف أحدهما.
- `tests/soldier_visual_check.gd` يكتب `docs/character/work/pose_dump.json` (مخرجات اختبار، غير مرفوعة).

---

## 7. كيف تبدأ الفحص العملي (للصديق)

1. `cd friend_hotzone && ../tools/bin/godot --headless --path . --import` مرة واحدة (يولّد `.godot/` وملفات `.import`).
2. شغّل الفحوص الأربعة أعلاه. المتوقع: `ANIMS_CHECK PASS`, `SOLDIER_VISUAL_CHECK PASS`, `CHARACTER_CHECK PASS`, `HEADLESS_CHECK OK`.
3. الفحص البصري داخل المحرك جرى لكل الـ79 مقطعًا ولانتقالات آلة الحالة: `tests/anim_capture.gd` ← `previews/ingame_*.jpg` (النتائج والملاحظات والإصلاحان في `docs/ANIMATION_VISUAL_QA_AR.md`). الفحص على هاتف أندرويد حقيقي ما زال مطلوبًا.
4. راجع §5 واختر: عظام أجزاء السلاح + نقاط الربط (يحتاج عملك في بلندر) قبل مقاطع `FP_*`.

الملفات الأساسية: `assets/models/characters/hotzone_anims.glb` (79 مقطعًا)، `game/soldier_visual.gd` (الربط)، `docs/character/work/hz_anim_clips.py` (الدفعة 1) و`hz_anim_clips2.py` (الدفعة 2) و`hz_anim_core.py` (المولّد/IK) و`build_anims.py` (التصدير) و`verify_anims.py` (الفحص) و`docs/ANIMATION_LIST_AR.md` (قائمة المقاطع).

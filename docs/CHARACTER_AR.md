# شخصية الجندي — MPFB 2 + ملابس عسكرية بـ MakeClothes

هذه هي شخصية المقاتلين في اللعبة الآن.
النموذج موجود في `assets/models/characters/hotzone_soldier.glb` وتستعمله اللعبة لكل المقاتلين
(البوتات والأعداء) عبر `game/soldier_visual.gd`. الجندي القديم `assets/models/soldier.glb` غير مستعمل في اللعبة.

## الصور
| الملف | المحتوى |
|---|---|
| `docs/character/character_three_quarter.png` | منظور 3/4 كامل (أفضل صورة للحكم) |
| `docs/character/character_front.png` | أمامي كامل |
| `docs/character/character_back.png` | خلفي كامل |
| `docs/character/character_upper.png` | النصف العلوي (الدرع، الخوذة، الراديو) |
| `docs/character/character_face.png` | الوجه عن قرب |
| `docs/character/character_pose.png` | اختبار الحركة: تحريك الهيكل للتأكد أن الملابس تتبع الجسم |
| `docs/character/refs/ref_character.jpg` | صورة المرجع (شخصية) — مولّدة كمرجع فقط، غير مستعملة في اللعبة |
| `docs/character/refs/ref_uniform.jpg` | صورة المرجع (زي عسكري) — مولّدة كمرجع فقط |

## ما ثُبّت
- **MPFB 2.0.18** (إضافة بلندر الرسمية): `extensions.blender.org/add-ons/mpfb/` — GPL-3.0+، الأصول CC0.
  ثُبّتت في بلندر 4.5.9 LTS.
- **حزمة أصول MakeHuman الأساسية** (280 MB، CC0): `makehuman_system_assets_cc0.zip`.
- **حزمة Skins 02** (76 MB، CC0): `skins02_cc0.zip` (فيها البشرة المستعملة).

## كيف صُنعت الشخصية (`docs/character/work/create_base.py`)
1. `HumanService.create_human` بقياسات: ذكر، عمر 0.56 (نحو 30 سنة)، عضلات 0.82، وزن 0.42،
   نسب 0.80، قوقازي 1.0.
2. 20 مؤشر تفاصيل: فك مربع، ذقن عريض وبارز، عظام وجنة، حاجب منخفض، أنف يوناني، صدر V، رقبة غليظة.
3. الهيكل: `game_engine` — 53 عظمة (نفس أسماء عظام Godot القياسية).
4. البشرة: `young_caucasian_male` (2048) + تلوين برونزي (×0.83، ×0.72) ← `hz_skin_diffuse.jpg` 1024.
5. العيون: `low-poly` بخامة `brownlight` 256.
6. الشعر: `short01` 512 (PNG بشفافية). الحواجب `eyebrow001` 256، الرموش `eyelashes01` 256.
7. الأسنان حُذفت لأنها لا تظهر.
8. حُفظت بصمات الشكل في الشبكة ثم كُبّرت الشخصية إلى 1.86 م (مؤشر الطول في MPFB لا يعمل في الوضع الخلفي).

## الملابس (`docs/character/work/create_clothes.py`)
كل قطعة بُنيت من سطح جسم الشخصية نفسه (انتفاخ على طول العمودي + قصّ بمستويات) أو نُمدجت من أشكال
أساسية، ثم مرّت في MakeClothes وأنتجت ملف `.mhclo` + `.obj` في `docs/character/work/clothes/`
(يمكن إعادة استعمالها على أي جسم MPFB آخر):

| القطعة | التصنيع | المثلثات (قبل/بعد التخفيف) | الخامة |
|---|---|---|---|
| `HZ_Shirt` قميص قتال أوليف | قشرة من الجسم + جيب صدر | 5076 → 3146 | `hz_fabric_olive` |
| `HZ_Trousers` بنطال كامو | قشرة من الجسم + جيبان جانبيان | 6560 → 3936 | `hz_camo` |
| `HZ_Vest` درع صفائحي رملي | قشرة + حمالتان + 3 جيوب ذخيرة + راديو وهوائي + جيب إداري + صفوف MOLLE خلفية | 2736 → 2462 | `hz_fabric_tan` |
| `HZ_Helmet` خوذة + سماعة | قبة + قاعدة NVG + قضبان جانبية + كيس خلفي + أشرطة ذقن + سماعتا أذن + ذراع ميكروفون | 1309 → 1203 | `hz_camo` + مطاط |
| `HZ_Boots` حذاء قتالي رملي | قشرة من القدمين + نعل + كعب + مقدمة | 5032 → 2766 | `hz_boot_suede` |
| `HZ_Gloves` قفازات تكتيكية | قشرة من الكفين | 6476 → 2718 | `hz_fabric_black` |
| `HZ_KneePads` واقيات ركب | صدفة + لوح + شريطان دائريان | 320 → 304 | `hz_fabric_od` |
| `HZ_Belt` حزام تكتيكي | شريط من الجسم + إبزيم + جيبان | 2980 → 1846 | `hz_fabric_black` |

الأنسجة (`hz_textures.py`): 7 صور 512² متكررة (كامو 4 ألوان + بقع، قماش أوليف/رملي/أسود/زيتوني،
جلد الحذاء، مطاط) مولّدة برمجيًا بـ numpy، بلا صور خارجية. الخامات النهائية 13 خامة في GLB.

## التحسين للهاتف (`docs/character/work/export_character.py`)
- تخفيف كل شبكة (Decimate Collapse) مع حفظ UV: الجسم 26,756 → 12,306 مثلثًا.
- تصغير الصور: البشرة 1024 JPEG، القماش 256 JPEG، الكامو 512 JPEG، الشعر 512 PNG، العيون/الحواجب/الرموش 256.
- دمج كل القطع في شبكة واحدة ملتزمة بالهيكل: **52,459 مثلثًا، 18 مادة، 53 عظمة**.
- الحجم النهائي: **7.44 MB** (GLB واحد بكل الصور).

## نتائج الفحص
- MakeClothes: 8/8 قطع `all_checks_ok=True`، بلا تحذيرات، وكل رأس له أوزان عظام (`unweighted 0`).
- الهندسة (بعد التخفيف): رؤوس حرة 0، أوجه صفرية المساحة 0، حواف بأكثر من وجهين 0،
  اتجاهات متضاربة 0. الحواف المفتوحة 3045 (طبيعية: القطع قشور مفتوحة عند الأكمام والأعناق
  والأحزمة؛ الجسم نفسه مغلق أسفلها فلا تُرى من الداخل).
- طبقة UV واحدة باسم `UVMap`، وكل الخامات مرتبطة بها.
- الأبعاد: 1.963 م حتى قمة الخوذة، القدمان عند الصفر.
- اختبار الحركة (`pose_test.py`): حُني المرفق والركبة وأُدير العمود الفقري والرأس، والملابس
  كلها تحركت مع الجسم (انظر `character_pose.png`).
- Godot 4.8 (بدون واجهة): `tests/character_check.gd` ← **PASS 10/10**: هيكل 53 عظمة، عظمة `hand_r`
  موجودة، شبكة واحدة، 52,459 مثلثًا، 18 خامة، UV، نواظم، أوزان، الطول 1.9–2.1 م، القدمان عند الصفر.

## هل تناسب الهاتف؟
- 52 ألف مثلث للشخصية كاملة (بما فيها الخوذة والدرع) و7.44 ميغابايت: 6 جنود = نحو 315 ألف مثلث.
  إن لزم التخفيف: تخفيض نسبة الجسم والملابس يعطي عددًا أقل من المثلثات.
- 18 خامة = 18 نداء رسم لكل جندي ظاهر. ممكن دمج الأقمشة في أطلس واحد لاحقًا إن لزم.
- لم يُقس الأداء على هاتف حقيقي بعد (لا هاتف في البيئة).

## أوامر إعادة البناء
```
cd projects/hotzone/docs/character/work
tools/blender/4.5/python/bin/python3.11 hz_textures.py tex        # الأنسجة
../../../../../tools/bin/blender -b --factory-startup --python create_base.py        # الشخصية (stage1_base.blend)
../../../../../tools/bin/blender -b stage1_base.blend --python create_clothes.py     # الملابس + MakeClothes (stage2_uniform.blend)
../../../../../tools/bin/blender -b stage2_uniform.blend --python export_character.py # التخفيف + الفحص + GLB
../../../../../tools/bin/blender -b stage3_final.blend --python render_stage.py -- final upper,face,front,three_quarter,back 26
../../../../../tools/bin/blender -b stage3_final.blend --python pose_test.py
# فحص Godot
tools/bin/godot --headless --path projects/hotzone --import
tools/bin/godot --headless --path projects/hotzone -s res://tests/character_check.gd
```

ملاحظة: `docs/character/.gdignore` يمنع Godot من استيراد ملفات العمل (خلافات `.blend` و`.obj` والصور المرجعية).

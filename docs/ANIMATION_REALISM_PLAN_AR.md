# HOTZONE — خطة تطوير أنميشنات واقعية (مرجع لكل أنميشن)

الهدف: كل أنميشن في `hotzone_anims.glb` (79 مقطعًا) يطابق مرجعًا واقعيًا (فيديو/صورة/كتيب عسكري). لا تنقل إلى أنميشن قادم قبل التحقق من جودة الحالي (لقطة + فحص رقمي).

## منهج العمل
1. بحث: العثور على مرجع قوي (فيديو/صورة/كتيب) للوضع/الحركة.
2. تعديل المقطع الإجرائي في `hz_anim_clips.py` / `hz_anim_clips2.py`.
3. إعادة البناء: `build_anims.py` → `verify_anims.py` (يجب 79/0).
4. فحص رقمي: `soldier_visual_check.gd` / `anims_check.gd` / `anim_layers_check.gd`.
5. فحص بصري: `render_merged.py` (لقطة 3/4 + جانب + أمام).
6. تحديث حالة المقطع في هذا الجدول.

## الحالة (مُحدَّث 2026-12-23)
| # | المقطع | المرجع (مختصر) | الحالة |
|---|---|---|---|
| 1 | L_IDLE | TC 3-22.9 / FM 3-22.9 stance | **مُصلح** |
| 2 | U_RIFLE_IDLE | TC 3-22.9 low-ready | **مُصلح** |
| 3 | L_WALK_F + 7 اتجاهات | ATP 3-21.18 / FM 21-75 | **مُصلح** |
| 4 | U_RIFLE_MOVE + 4 فئات (SHOTGUN/BOLT/LEVER/PISTOL) | TC 3-22.9 moving while shooting | **مُصلح** |
| 5 | L_SPRINT_F + FL/FR | Fort Benning Rush / PLF | **مُصلح** |
| 6 | U_RIFLE_SPRINT + 4 فئات | PLF / ATP 3-21.18 | **مُصلح** |
| 7 | U_RIFLE_AIM + 4 فئات | TC 3-22.9 / MCRP 3-01A stock weld | **مُصلح** |
| 8 | U_RIFLE_RELOAD (ak47/mp5/m14/suomi) | machsakai AK reload | مُراجع (من prior batch) |
| 9 | F_DEATH_BACK/FRONT/HEAD | Jungbluth hit reactions | مُراجع (من prior batch) |
| 10 | F_GRENADE_OVER/UNDER | TC 3-25.150 | مُراجع (من prior batch) |
| 11 | F_MELEE_SLASH_L/R/STAB | FM 3-25.150 | مُراجع (من prior batch) |
| 12 | L_FALL / L_JUMP / L_LAND / L_LAND_HARD | PLF | مُراجع (من prior batch) |
| 13 | L_CROUCH_IDLE / L_CROUCH_F + 7 اتجاهات | TC 3-22.9 squatting | مُراجع (من prior batch) |
| 14 | L_TO_CROUCH / L_TO_STAND | TC 3-22.9 | مُراجع (من prior batch) |
| 15 | F_SPAWN | — | مُراجع (من prior batch) |
| 16 | U_*_AIR / U_*_RAISE (4 فئات) | — | مُراجع (من prior batch) |
| 17 | U_BOLT_*/U_LEVER_*/U_PISTOL_*/U_SHOTGUN_* reloads | per-weapon | مُراجع (من prior batch) |

## ملاحظات
- `w_hip()` now ~20° down (alert-ready); idle barrel-lock weight = 0.0.
- `render_merged.py` يدمج L+U للفحص البصري.
- لا صور rendered (Xvfb غير متاح) — لقطات Cycles فقط.
- جميع الفحوص (verify 79/0، anims_check، anim_layers_check 79/79، soldier_visual_check، fpv_view_check) تمر.
- GLB md5: d04f7c050c4ec9b50d2267c745be10b5.

// ============================================================================
//  美图秀秀(修图VIP).dylib  —— 完整源码等价还原 (v2, 已适配目标 12.23.5)
//  目标: MTXX (com.meitu.mtxx)  二进制 12.23.5 (117953)
//  还原依据: 原 dylib __text 全部指令反汇编 + __cstring/__objc_methname/__bss
//  原插件共 12 处 MSHookMessageEx, 本文件 1:1 还原, 无增删
//
//  v2 相对 v1 的 3 处修正（原因见 还原差异核对.md）:
//   1) 两个 Swift 类: 原二进制名为 _TtC18MTXXCosmesisModule24/31...,
//      当前 App 已迁到 _TtC13MTImageEditor24/31...，改为双名运行时查找
//   2) GDTAdManager / GDTUnifiedNativeAdViewImp 位于 GDTMobSDK.framework,
//      不在主二进制内，改为运行时延迟绑定
//   3) 其余 8 处类名/方法名与主二进制完全一致，保持 %hook
// ============================================================================

#import <substrate.h>
#import <objc/runtime.h>
#import <Foundation/Foundation.h>
#include <stdarg.h>

// ---------------------------------------------------------------------------
// 通用工具: 在多个候选类名中找第一个存在的类，对其方法下钩
// 返回 YES 表示绑定成功
// ---------------------------------------------------------------------------
static BOOL MTXXHookByName(const char *selName, IMP replacement, IMP *original,
                           const char *className, ...) {
    SEL sel = sel_registerName(selName);
    va_list ap;
    va_start(ap, className);
    const char *name = className;
    Class target = nil;
    while (name) {
        target = objc_getClass(name);
        if (target) break;
        name = va_arg(ap, const char *);
    }
    va_end(ap);
    if (!target) return NO;
    MSHookMessageEx(target, sel, replacement, original);
    return YES;
}

// ============================================================================
// 第 1~10 处: 主二进制内类，类名/方法名已逐一核对存在
// ============================================================================

// 【1】offset 0x4034  MSHookMessageEx(objc_getClass("BUNativeAdsManager"), "setDelegate:", nullsub_1, ...)
//      nullsub_1: ret
%hook BUNativeAdsManager
- (void)setDelegate:(id)delegate {}
%end

// 【4】offset 0x40a8  MSHookMessageEx(objc_getClass("MTBMediaAdView"), "loadAd", nullsub_3, ...)
//      nullsub_3: ret
%hook MTBMediaAdView
- (void)loadAd {}
%end

// 【5】offset 0x40d4  MSHookMessageEx(objc_getClass("MTClassifyManagedObject"), "isVip", sub_4200, ...)
//      sub_4200: mov w0,#0; ret
// v3 新增 isVipCanUsed：0x113a0e704  bl isVip → cbz w0,+0x74(直接返回1) ; … ; 返回 and w0,#1
//      即「非 VIP 素材直接判可用」，返回 1 = 放行。内部兜底钩为 YES。
%hook MTClassifyManagedObject
- (BOOL)isVip { return NO; }
- (BOOL)isVipCanUsed { return YES; }
%end

// 【6】offset 0x40f8  MSHookMessageEx(objc_getClass("MTFontManagedObject"), "isVip", sub_4208, ...)
//      sub_4208: mov w0,#0; ret
// v3 新增 isVipMaterialCanUsed：0x113a0e7b0，bl isVip → cbz 分支切到 mov w20,#1（可用）
%hook MTFontManagedObject
- (BOOL)isVip { return NO; }
- (BOOL)isVipMaterialCanUsed { return YES; }
%end

// v3 新增：字体详情页同构门禁（0x113a433d0，结构与 MTFontManagedObject 一致）
%hook MTTextFontDetail
- (BOOL)isVip { return NO; }
- (BOOL)isVipMaterialCanUsed { return YES; }
%end

// 【7/8/9】offset 0x4124 / 0x4144 / 0x4160 (同一类连续三次)
//      sub_4210 / sub_4218 / sub_4220 均为 mov w0,#0; ret
%hook MTMaterialManagedObject
- (BOOL)isVipMaterialCanUsed { return YES; }
- (BOOL)isPurchased          { return NO; }
- (BOOL)isVip                { return NO; }
// v3 新增: 0x113a1c5fc  bl isVip → tbnz ok1 ; bl isSinglePurchase → cbz ret0 ; ok1: bl isVip
//          → cbz next2 ; … ; next2: bl isPurchased → tbz ret0 ; ret: return 1
//          返回值 1 = 可用。真实 objc 调用点 2 处（0x10d4720f0 / 0x10d618118），直接放行链。
- (BOOL)isVipMaterialCanUsedFilterFreeLimit { return YES; }
// v3 新增（低置信）: 0x113681600  bl limitTrial ; cmn w0,#1 ; cset w0,eq
//          置 NO = 不处于试用限制。真实 objc 调用点 0，仅作内部兜底。
- (BOOL)isLimitTrial { return NO; }
%end

// 【10】offset 0x4188  MSHookMessageEx(objc_getClass("MTXXAppDelegate"), "splashAdShouldAppear", sub_4228, ...)
//       sub_4228: mov w0,#0; ret
%hook MTXXAppDelegate
- (BOOL)splashAdShouldAppear { return NO; }
%end

// ============================================================================
// 第 2、3 处: 广告 SDK 类位于 GDTMobSDK.framework，运行时延迟绑定
//   【2】offset 0x405c  "GDTAdManager" "init" -> sub_41E0: objc_release(self); return nil
//   【3】offset 0x4080  "GDTUnifiedNativeAdViewImp" "setDelegate:" -> nullsub_2: ret
// ============================================================================
static IMP orig_GDTAdManager_init = NULL;
static id repl_GDTAdManager_init(id self, SEL _cmd) {
    if (orig_GDTAdManager_init) {
        // 原实现等价于: objc_release(self); return nil
    }
    return nil;
}
static void repl_GDTUnifiedNativeAdViewImp_setDelegate(id self, SEL _cmd, id delegate) {
    // 空实现
}

static void MTXXBindGDT(void) {
    MTXXHookByName("init", (IMP)repl_GDTAdManager_init, &orig_GDTAdManager_init,
                   "GDTAdManager", NULL);
    MTXXHookByName("setDelegate:", (IMP)repl_GDTUnifiedNativeAdViewImp_setDelegate, NULL,
                   "GDTUnifiedNativeAdViewImp", NULL);
}

// ============================================================================
// 第 11、12 处: Swift 类，模块前缀随版本变化，双名兼容
//   【11】offset 0x41ac  "...CosmesisFunctionMaterial" "isVip" -> sub_4230: mov w0,#0; ret
//        原二进制名 _TtC18MTXXCosmesisModule24CosmesisFunctionMaterial
//        当前 App 名 _TtC13MTImageEditor24CosmesisFunctionMaterial
//   【12】offset 0x41b8  "...CosmesisFunctionVipBridgeModule" "isVip" -> sub_4238: mov w0,#0; ret
//        原二进制名 _TtC18MTXXCosmesisModule31CosmesisFunctionVipBridgeModule
//        当前 App 名 _TtC13MTImageEditor31CosmesisFunctionVipBridgeModule
// ============================================================================
static BOOL repl_isVip_0(id self, SEL _cmd) { return NO; }

static void MTXXBindCosmesis(void) {
    MTXXHookByName("isVip", (IMP)repl_isVip_0, NULL,
                   "_TtC13MTImageEditor24CosmesisFunctionMaterial",
                   "_TtC18MTXXCosmesisModule24CosmesisFunctionMaterial", NULL);
    MTXXHookByName("isVip", (IMP)repl_isVip_0, NULL,
                   "_TtC13MTImageEditor31CosmesisFunctionVipBridgeModule",
                   "_TtC18MTXXCosmesisModule31CosmesisFunctionVipBridgeModule", NULL);
}

// ============================================================================
//  v3 追加区 —— 以下每条均在 MTXX 12.23.5 主二进制内取证通过
//  取证标准: ① 实现为纯读本地成员/位标志 (PURE-LOCAL)
//            ② 调用方直接拿返回值做放行分支 (非跳过分支旁路)
//            ③ 调用点非选择器跳板 (排除 b+bl 形态的 __text 跳板区)
// ============================================================================

// ---------------------------------------------------------------------------
// A1. "特效"面板素材 isVip —— 全部 ldrb w0,[x0,#8或#9] ; ret  (纯位/字节读取)
//     置 NO = 伪装成免费素材放行。类名与 IMP 均逐条核对。
// ---------------------------------------------------------------------------
// 0x106436ea0  ldrb w0,[x0,#8]
%hook LFEffectFaceRemoldMaterialParam
- (BOOL)isVip { return NO; }
%end
// 0x10644213c  ldrb w0,[x0,#8]
%hook LFEffectMakeUpData
- (BOOL)isVip { return NO; }
%end
// 0x106446b18  ldrb w0,[x0,#8]
%hook LFEffectOneClickBeautyMaterial
- (BOOL)isVip { return NO; }
%end
// 0x1064476c4  ldrb w0,[x0,#8]
%hook LFEffectSkinWhitenMaterialParam
- (BOOL)isVip { return NO; }
%end
// 0x10642d2c8  ldrb w0,[x0,#8]
%hook LFEffectSkinWhiteningMaterial
- (BOOL)isVip { return NO; }
%end
// 0x10c1e0c64  ldrb w0,[x0,#8]
%hook MTIKBronzerMaterialInfo
- (BOOL)isVip { return NO; }
%end
// 0x10c3d8404  ldrb w0,[x0,#8]
%hook MTIKEyeLidParam
- (BOOL)isVip { return NO; }
%end
// 0x10c745c98  ldrb w0,[x0,#9]
%hook MTIKMakeupParam
- (BOOL)isVip { return NO; }
%end
// 0x10c3fb670  ldrb w0,[x0,#8]
%hook CatchLightModel
- (BOOL)isVip { return NO; }
%end
// 0x10c3fb7ac  ldrb w0,[x0,#9]
%hook HighDofEyelidModel
- (BOOL)isVip { return NO; }
%end

// ---------------------------------------------------------------------------
// D. 保存 / 导出布尔门 —— 纯本地 getter，且调用方为直接放行分支
// ---------------------------------------------------------------------------
// 0x10f0ec448  ldrb w0,[x0,#0xc] ; ret ; 调用点 0x10f0eada8: cbz w0 -> 跳过导出校验
%hook MTMediaPlayer
- (BOOL)enabledExportVideoVerifyValid { return YES; }
%end
// 0x1128fff88  ldrb w0,[x0,#8] ; ret ; 调用点 0x1128ff668 / 0x1128ff9fc
%hook MTWebViewImagePickerManager
- (BOOL)saveToAlbum { return YES; }
%end
// 0x11298dec0  bl hasConfigurationIssue ; eor w0,w0,#1 ; 调用点 4 处
%hook MTOnlineModelDemoFirstItem
- (BOOL)canDownload { return YES; }
%end

// ============================================================================
//  Swift 类 Hook 绑定区（_TtC 前缀，必须运行时 objc_getClass，不能写死 %hook）
// ============================================================================
static BOOL repl_retNO(id self, SEL _cmd) { return NO; }

static void MTXXBindV3(void) {
    // ---- A2. 素材模型基类 isVip（位标志，均 PURE-LOCAL）
    //  0x113a9d890  ldrb w8,[x19,#off]; ubfx w0,w8,#3,#1
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL,
                   "_TtC16MTXXMaterialBase20MXBFuncMaterialModel", NULL);
    //  0x113a66e00  Swift getter + blr + and #1
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL,
                   "_TtC16MTXXMaterialBase24MXBFuncMaterialCellModel", NULL);
    //  0x113a5fa48  同构 getter
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL,
                   "_TtC16MTXXMaterialBase27MXBFuncFormulaMaterialModel", NULL);

    // ---- A3. 恒 YES 实现（mov w0,#1;ret）→ 钩成 NO 才等于放开
    //     以下 10 条 isVip 原始字节均为 20 00 80 52 C0 03 5F D6
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor18MXBGenFillMaterial", NULL);          // 0x10a31dacc
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor18MXBEnhanceAddModel", NULL);          // 0x10a599b08
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor22MXBGenFillAreaMaterial", NULL);      // 0x10a31db38
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor23MXBEditAIExtendMaterial", NULL);     // 0x109f82b50
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor25EnhanceRemoveDustMaterial", NULL);   // 0x10a2327c8
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor26EnhanceNoiseCancelMaterial", NULL);  // 0x10a23283c
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtCC13MTImageEditor18MTXTracelessHelper8VipModel", NULL);// 0x109b9abc4
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtCC13MTImageEditor24MTXFormatTransformHelper8VipModel", NULL); // 0x109ab4ecc
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor20MXBAutoBrushVipModel", NULL);        // 0x109cfbc10
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC13MTImageEditor28MXBEnhanceSkinBeautyVipModel", NULL); // 0x10a143d68
    // 拼图进阶布局（同恒 YES 实现）
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL, "_TtC14MTPuzzleModule28MTPuzzleAdvanceLayoutSubView", NULL); // 0x10f66a228
    // 壁纸 VIP 素材（同恒 YES 实现）
    MTXXHookByName("isVip", (IMP)repl_retNO, NULL,
                   "_TtCFC13MTImageEditor24MXWallpaperViewComponent24getWallpaperVipMaterialsFC17MTImageKitService16RenderCombinederGSaP11MTVIPModule21MTVipMaterialProtocol__L_20WallpaperVipMaterial", NULL); // 0x10a979240

    // ---- C. 次数 / 限免（Swift getter，objc 调用点 0，仅作兜底；见文末置信说明）
    MTXXHookByName("ignoreVip",    (IMP)repl_retNO, NULL, "_TtC16MTXXMaterialBase24MXBFuncMaterialCellModel", NULL); // 0x113a601d4 ldrb w0,[x19,#ivar]
    MTXXHookByName("isTrail",      (IMP)repl_retNO, NULL, "_TtC16MTXXMaterialBase20MXBFuncMaterialModel", NULL);     // 0x113a9fb40
    MTXXHookByName("isTimeLimit",  (IMP)repl_retNO, NULL, "_TtC16MTXXMaterialBase20MXBFuncMaterialModel", NULL);     // 0x113a9db00
    MTXXHookByName("isLimitFree",  (IMP)repl_retNO, NULL, "_TtC16MTXXMaterialBase24MXBFuncMaterialCellModel", NULL); // 0x113a62ee0
    MTXXHookByName("isLimitTrial", (IMP)repl_retNO, NULL, "_TtC16MTXXMaterialBase24MXBFuncMaterialCellModel", NULL); // 0x113a62fe8
}

// ============================================================================
// 构造入口（对应原 __init_offsets -> sub_4000）
// 主二进制类由 Logos 在加载时自动绑定；
// GDT/Cosmesis 在启动完成后延迟绑定，确保相关模块已载入。
// ============================================================================
%ctor {
    MTXXBindCosmesis();          // 主二进制内 Swift 类，加载时即可
    MTXXBindV3();                // v3 新增 Swift 类
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MTXXBindGDT();           // GDTMobSDK 可能稍后加载，延迟重试
        MTXXBindCosmesis();      // 兜底再试一次
        MTXXBindV3();            // 兜底再试一次
    });
}

// ============================================================================
//  取证结论 / 做不到项（严禁臆造，以下均经全库扫描 0 命中或无双向证据）
// ----------------------------------------------------------------------------
//  【不存在】用户点名但主二进制 0 命中的符号：
//    canExport / canSave / exportVideo / canUseFree / freeLimit / remainCount /
//    limitCount / hasRight / hasPermission / canUsed / canWatermark /
//    shouldShowWatermark / hasVipRight / checkRight / isRightAvailable
//    ——全库无此类方法，写进代码只会编译出无效钩子，故不写。
//
//  【前缀家族为空】MTFilter* / MTSticker* / MTTextTemplate* / MTEffect* 前缀下
//    无任何 isVip 方法。真正承载特效 VIP 标记的是：
//    LFEffect*（5 类）+ MTIK*（3 类）+ CatchLightModel / HighDofEyelidModel（已在 A1）
//
//  【水印组 —— 做不到】
//    真实存在的布尔 getter 有：MTPublishConfiguration.needWatermark /
//    canChangeWatermark、MTMediaBrowser.showWatermark、MTCommonUserSet.save_pic_with_watermark、
//    AIWaterMarkManager.isWaterMarkEnabledInstance / canShowWatermark: 等 17 个。
//    但全部为 Swift 存储属性 getter 或渲染层参数读取，objc 真实调用点 = 0
//    （调用全被 Swift 内联），Hook 不落在任何放行分支上；水印是在渲染管线里
//    按素材/模板配置直接贴合，不存在单一布尔门可关。故水印「做不到」。
//
//  【次数限制 —— 低置信】
//    MTSubscriptionFunctionPriceInfo.freeCount / rightCount / consumeCount、
//    MTSubscriptionFunctionList.limitVal、MTSubscriptionFunctionStrateg.isFree
//    实现均为纯本地（ldr/ldrb ; ret），但 objc 调用点 = 0（模型仅被反序列化，
//    取值方为 Swift 内联）。已写入的 isLimitTrial/isTrail/isTimeLimit/isLimitFree
//    /isLimitTrial(CellModel) 同样处于低置信档，保留作兜底，可能无效。
//    真正的次数扣减若发生在服务端（限免次数由接口下发），本地 Hook 无法绕过。
// ============================================================================

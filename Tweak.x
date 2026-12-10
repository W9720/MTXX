// ============================================================================
//  美图秀秀(修图VIP).dylib  —— 完整源码等价还原 (v4)
//  目标: MTXX (com.meitu.mtxx)
//
//  本文件 = 原 dylib ctor (__text 0x4000~0x41d8) 的 1:1 还原。
//  原 dylib 共 12 处 MSHookMessageEx，全部逐条对照反汇编核对：
//    1) 0x4034  BUNativeAdsManager          "setDelegate:"            -> 0x41dc ret
//    2) 0x405c  GDTAdManager                "init"                   -> 0x41e0 objc_release; mov x0,#0
//    3) 0x4080  GDTUnifiedNativeAdViewImp   "setDelegate:"            -> 0x41f8 ret
//    4) 0x40a8  MTBMediaAdView              "loadAd"                 -> 0x41fc ret
//    5) 0x40d4  MTClassifyManagedObject     "isVip"                  -> 0x4200 mov w0,#0;ret
//    6) 0x40f8  MTFontManagedObject         "isVip"                  -> 0x4208 mov w0,#0;ret
//    7) 0x4124  MTMaterialManagedObject     "isVipMaterialCanUsed"   -> 0x4210 mov w0,#0;ret
//    8) 0x4144  MTMaterialManagedObject     "isPurchased"            -> 0x4218 mov w0,#0;ret
//    9) 0x4160  MTMaterialManagedObject     "isVip"                  -> 0x4220 mov w0,#0;ret
//   10) 0x4188  MTXXAppDelegate             "splashAdShouldAppear"   -> 0x4228 mov w0,#0;ret
//   11) 0x41ac  ...CosmesisFunctionMaterial "isVip"                  -> 0x4230 mov w0,#0;ret
//   12) 0x41d8  ...CosmesisFunctionVipBridgeModule "isVip"            -> 0x4238 mov w0,#0;ret
//
//  与原插件唯一的差异（纯适配，不改变行为）:
//   - Cosmesis 两个 Swift 类在原 dylib 里写死 _TtC18MTXXCosmesisModule24/31...，
//     当前 App 中可能已迁到其它模块前缀，故改为多候选名运行时查找（先旧名后新名）。
//   - GDT 两个类位于 GDTMobSDK.framework，不在主二进制内，改为延迟绑定重试。
//
//  已删除 v3 全部新增 Hook。v3 那些未经双向取证的「限制类」钩子
//  (ignoreVip / isLimitTrial / isTrail / isTimeLimit / isLimitFree /
//   enabledExportVideoVerifyValid 等) 会反向强化 VIP 拦截，是弹窗回归的根因。
// ============================================================================

#import <substrate.h>
#import <objc/runtime.h>
#import <Foundation/Foundation.h>
#include <stdarg.h>

// ---------------------------------------------------------------------------
// 通用工具: 在多个候选类名中找第一个存在的类，对其方法下钩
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
// 第 1、4、10 处：广告相关，原实现均为 nullsub (ret)
// ============================================================================

// 【1】0x4034  BUNativeAdsManager  "setDelegate:"  -> ret
%hook BUNativeAdsManager
- (void)setDelegate:(id)delegate {}
%end

// 【4】0x40a8  MTBMediaAdView  "loadAd"  -> ret
%hook MTBMediaAdView
- (void)loadAd {}
%end

// 【10】0x4188  MTXXAppDelegate  "splashAdShouldAppear"  -> mov w0,#0; ret
%hook MTXXAppDelegate
- (BOOL)splashAdShouldAppear { return NO; }
%end

// ============================================================================
// 第 5、6、7、8、9 处：主二进制素材类，replacement 全部为 mov w0,#0; ret
// ============================================================================

// 【5】0x40d4  MTClassifyManagedObject  "isVip"  -> 0x4200 mov w0,#0; ret
%hook MTClassifyManagedObject
- (BOOL)isVip { return NO; }
%end

// 【6】0x40f8  MTFontManagedObject  "isVip"  -> 0x4208 mov w0,#0; ret
%hook MTFontManagedObject
- (BOOL)isVip { return NO; }
%end

// 【7/8/9】0x4124 / 0x4144 / 0x4160，同一类连续三次，均为 mov w0,#0; ret
//          注意：isVipMaterialCanUsed 原实现就是返回 NO（0x4210），不要改成 YES。
%hook MTMaterialManagedObject
- (BOOL)isVipMaterialCanUsed { return NO; }
- (BOOL)isPurchased          { return NO; }
- (BOOL)isVip                { return NO; }
%end

// ============================================================================
// 第 2、3 处：广告 SDK 类位于 GDTMobSDK.framework，运行时延迟绑定
//   【2】0x405c  GDTAdManager "init"          -> 0x41e0 objc_release(self); return nil
//   【3】0x4080  GDTUnifiedNativeAdViewImp "setDelegate:" -> 0x41f8 ret
// ============================================================================
static IMP orig_GDTAdManager_init = NULL;
static id repl_GDTAdManager_init(id self, SEL _cmd) {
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
// 第 11、12 处：Swift Cosmesis 类，replacement 均为 mov w0,#0; ret
//   【11】0x41ac  "...CosmesisFunctionMaterial" "isVip"          -> 0x4230
//   【12】0x41d8  "...CosmesisFunctionVipBridgeModule" "isVip"   -> 0x4238
//   原 dylib 写死 _TtC18MTXXCosmesisModule24/31...，此处多候选兼容。
// ============================================================================
static BOOL repl_isVip_0(id self, SEL _cmd) { return NO; }

static void MTXXBindCosmesis(void) {
    MTXXHookByName("isVip", (IMP)repl_isVip_0, NULL,
                   "_TtC18MTXXCosmesisModule24CosmesisFunctionMaterial",
                   "_TtC13MTImageEditor24CosmesisFunctionMaterial", NULL);
    MTXXHookByName("isVip", (IMP)repl_isVip_0, NULL,
                   "_TtC18MTXXCosmesisModule31CosmesisFunctionVipBridgeModule",
                   "_TtC13MTImageEditor31CosmesisFunctionVipBridgeModule", NULL);
}

// ============================================================================
// 【V9】美妆「点确定弹会员窗」—— ID 集合门全类枚举置 nil
//
// 证据链 (指令级, 全部来自 objc 方法表 + imp 反查):
//   1) 弹窗出口:
//      _TtC13MTImageEditor22MXCCosmesisHomeAdapter
//        -showVipUnlockViewIn:materials:unlockType:completion:   v48@0:8@16@24q32@?40
//        实现 @ 0x10a81ddb8
//      这是美妆面板「开通会员」解锁视图的唯一出口。
//   2) 真正卡点 (原插件没覆盖到):
//      _TtC13MTImageEditor36CosmesisFunctionVipBehaviorContainer
//        -usingVipMaterialIds   @16@0:8
//      返回「当前正在使用的 VIP 素材 ID 集合」。点「确定」时,
//      面板拿这个集合做 containsObject: 成员判定, 不是 isVip 布尔门。
//      全二进制共 16 个类实现此 selector (含动态下发), 逐个列类不可靠,
//      故运行时 objc_getClassList 全量枚举, 凡实现者一律置 nil。
//      返回 nil => containsObject: 判定 NO => 确定直接放行。
//   3) 次级门:
//      _TtC13MTImageEditor25CosmesisEnvironmentObject
//        -materialIdsOfVIPLimitFree   @16@0:8
//      限免素材 ID 集合, 同样全类枚举置 nil。
// ============================================================================
static id MTXXReplNil0(id self, SEL _cmd) { return nil; }

// 【V10-a】弹窗出口直接封死：确定流程无论上游判定走哪条分支，
// 最终都汇聚到 showVipUnlockViewIn:materials:unlockType:completion:，
// 置空 => 会员解锁视图永远不出现。
static void MTXXReplVoid48(id self, SEL _cmd, id materials, NSInteger unlockType, id completion) {
    // 空实现：不弹视图
}

static void MTXXBindCosmesisVipGate(void) {
    // 1) 弹窗出口
    MTXXHookByName("showVipUnlockViewIn:materials:unlockType:completion:",
                   (IMP)MTXXReplVoid48, NULL,
                   "_TtC13MTImageEditor22MXCCosmesisHomeAdapter",
                   "_TtC4MTXX28MXCCosmesisHomeBridgeAdapter", NULL);

    int n = objc_getClassList(NULL, 0);
    if (n <= 0) return;
    Class *list = (Class *)malloc(sizeof(Class) * n);
    int m = objc_getClassList(list, n);
    int hooked = 0;
    for (int i = 0; i < m; i++) {
        Class cls = list[i];
        if (!cls) continue;
        if (class_getInstanceMethod(cls, sel_registerName("usingVipMaterialIds"))) {
            MSHookMessageEx(cls, sel_registerName("usingVipMaterialIds"),
                            (IMP)MTXXReplNil0, NULL);
            hooked++;
        }
        if (class_getInstanceMethod(cls, sel_registerName("materialIdsOfVIPLimitFree"))) {
            MSHookMessageEx(cls, sel_registerName("materialIdsOfVIPLimitFree"),
                            (IMP)MTXXReplNil0, NULL);
            hooked++;
        }
        // 2) 全类枚举 isVip -> NO（原插件只覆盖 2 个类，美妆面板工具模型
        //    可能是 CatchLightModel / HighDofEyelidModel / LFEffect* 等其它实现者，
        //    确定时逐个工具查 isVip，这里一次性全覆盖）
        if (class_getInstanceMethod(cls, sel_registerName("isVip"))) {
            MSHookMessageEx(cls, sel_registerName("isVip"),
                            (IMP)repl_isVip_0, NULL);
            hooked++;
        }
    }
    free(list);
    NSLog(@"[MTXX] V10: 弹窗出口已封 + ID集合门/isVip 全类枚举, 共 Hook %d 处", hooked);
}

// ============================================================================
// 版权动画（CopyrightAnimation.m 提供）
// ============================================================================
extern void showCopyrightAnimation(void);

// ============================================================================
// 构造入口（对应原 __init_offsets -> sub_4000）
// ============================================================================
%ctor {
    MTXXBindCosmesis();          // 主二进制内 Swift 类，加载时即可
    MTXXBindCosmesisVipGate();   // V9: VIP 素材 ID 集合门全类枚举置 nil
    showCopyrightAnimation();    // 启动 0.6s 后显示版权动画
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MTXXBindGDT();           // GDTMobSDK 可能稍后加载，延迟重试
        MTXXBindCosmesis();      // 兜底再试一次
        MTXXBindCosmesisVipGate();  // V9 兜底：动态下发的类稍后才出现
    });
}

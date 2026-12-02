#!/usr/bin/env python3
"""Writes ios/Vorleser.xcodeproj. Run again after adding or renaming a source file."""
import hashlib, os
os.chdir(os.path.dirname(os.path.abspath(__file__)))
uid = lambda s: hashlib.md5(s.encode()).hexdigest()[:24].upper()
V, W = "../Sources/Vorleser/", "../Sources/VorleserWidget/"
APP = ["App/VorleserApp.swift", "App/ReviewScreen.swift", "App/ListScreens.swift",
       V + "VocabStore.swift", V + "PackStore.swift", V + "Log.swift", W + "WidgetPalette.swift"]
WID = [W + f for f in ("VorleserWidgets.swift", "WordWidget.swift", "ArticleWidget.swift", "WidgetPalette.swift")]
APPR = ["App/Assets.xcassets", "../Resources/Packs", "../Resources/Fonts/VT323-Regular.ttf"]
WIDR = ["../Resources/Fonts/VT323-Regular.ttf"]
KIND = {".swift": "sourcecode.swift", ".xcassets": "folder.assetcatalog", ".ttf": "file", "": "folder", ".xcconfig": "text.xcconfig"}
o = []
def obj(i, isa, **kw):
    def f(v):
        if isinstance(v, dict): return "{" + "".join(f'"{a}" = {f(b)}; ' for a, b in v.items()) + "}"
        if isinstance(v, (list, tuple)): return "(" + "".join(f(x) + ", " for x in v) + ")"
        return '"' + str(v).replace("\\", "\\\\").replace('"', '\\"') + '"'
    o.append(f"\t\t{i} = {{isa = {isa}; " + "".join(f"{k} = {f(v)}; " for k, v in kw.items()) + "};")
    return i
files = {p: obj(uid("f" + p), "PBXFileReference", lastKnownFileType=KIND[os.path.splitext(p)[1]], name=os.path.basename(p), path=p, sourceTree="<group>")
         for p in dict.fromkeys(APP + WID + APPR + WIDR + ["Config/Base.xcconfig"])}
def phase(t, isa, items):
    b = [obj(uid(t + isa + p), "PBXBuildFile", fileRef=files[p]) for p in items]
    return obj(uid(t + isa), isa, buildActionMask=2147483647, files=b, runOnlyForDeploymentPostprocessing=0)
def configs(t, s, base=False):
    ids = []
    for c in ("Debug", "Release"):
        extra = {"baseConfigurationReference": files["Config/Base.xcconfig"]} if base else {}
        d = dict(s)
        if base: d.update({"ONLY_ACTIVE_ARCH": "YES", "SWIFT_OPTIMIZATION_LEVEL": "-Onone", "ENABLE_TESTABILITY": "YES", "DEBUG_INFORMATION_FORMAT": "dwarf"} if c == "Debug" else {"SWIFT_COMPILATION_MODE": "wholemodule", "VALIDATE_PRODUCT": "YES"})
        ids.append(obj(uid(t + c), "XCBuildConfiguration", name=c, buildSettings=d, **extra))
    return obj(uid(t + "cfg"), "XCConfigurationList", buildConfigurations=ids, defaultConfigurationIsVisible=0, defaultConfigurationName="Release")
common = {"CODE_SIGN_STYLE": "Automatic", "CODE_SIGN_ENTITLEMENTS": "Config/Vorleser.entitlements", "GENERATE_INFOPLIST_FILE": "YES",
          "CURRENT_PROJECT_VERSION": "1", "MARKETING_VERSION": "1.0", "TARGETED_DEVICE_FAMILY": "1", "SWIFT_VERSION": "5.0", "SWIFT_EMIT_LOC_STRINGS": "NO",
          "PRODUCT_NAME": "$(TARGET_NAME)", "INFOPLIST_KEY_CFBundleDisplayName": "Vorleser"}
app, wid, proj = uid("app"), uid("wid"), uid("proj")
pa = obj(uid("pa"), "PBXFileReference", explicitFileType="wrapper.application", includeInIndex=0, path="Vorleser.app", sourceTree="BUILT_PRODUCTS_DIR")
pw = obj(uid("pw"), "PBXFileReference", explicitFileType="wrapper.app-extension", includeInIndex=0, path="VorleserWidget.appex", sourceTree="BUILT_PRODUCTS_DIR")
embed = obj(uid("embed"), "PBXCopyFilesBuildPhase", buildActionMask=2147483647, dstPath="", dstSubfolderSpec=13, name="Embed Widget", runOnlyForDeploymentPostprocessing=0,
            files=[obj(uid("embedf"), "PBXBuildFile", fileRef=pw, settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]})])
proxy = obj(uid("proxy"), "PBXContainerItemProxy", containerPortal=proj, proxyType=1, remoteGlobalIDString=wid, remoteInfo="VorleserWidget")
dep = obj(uid("dep"), "PBXTargetDependency", target=wid, targetProxy=proxy)
obj(wid, "PBXNativeTarget", name="VorleserWidget", productName="VorleserWidget", productReference=pw, productType="com.apple.product-type.app-extension", buildRules=[], dependencies=[],
    buildPhases=[phase("w", "PBXSourcesBuildPhase", WID), phase("w", "PBXResourcesBuildPhase", WIDR)],
    buildConfigurationList=configs("w", {**common, "INFOPLIST_FILE": "Config/Widget.plist", "PRODUCT_BUNDLE_IDENTIFIER": "app.vorleser.ios.widget", "APPLICATION_EXTENSION_API_ONLY": "YES", "SKIP_INSTALL": "YES",
        "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks"}))
obj(app, "PBXNativeTarget", name="Vorleser", productName="Vorleser", productReference=pa, productType="com.apple.product-type.application", buildRules=[], dependencies=[dep],
    buildPhases=[phase("a", "PBXSourcesBuildPhase", APP), phase("a", "PBXResourcesBuildPhase", APPR), embed],
    buildConfigurationList=configs("a", {**common, "INFOPLIST_FILE": "Config/App.plist", "PRODUCT_BUNDLE_IDENTIFIER": "app.vorleser.ios", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor", "INFOPLIST_KEY_UILaunchScreen_Generation": "YES", "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait", "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks"}))
grp = lambda n, c: obj(uid("g" + n), "PBXGroup", children=c, name=n, sourceTree="<group>")
shared = [p for p in files if p.startswith("..")]
root = obj(uid("root"), "PBXGroup", sourceTree="<group>", children=[grp("App", [files[p] for p in files if p.startswith("App")]), grp("Shared with Mac", [files[p] for p in shared]), files["Config/Base.xcconfig"], grp("Products", [pa, pw])])
obj(proj, "PBXProject", attributes={"LastUpgradeCheck": "2700", "BuildIndependentTargetsInParallel": "1"}, compatibilityVersion="Xcode 14.0", developmentRegion="vi", hasScannedForEncodings=0,
    knownRegions=["vi", "Base"], mainGroup=root, productRefGroup=uid("gProducts"), projectDirPath="", projectRoot="", targets=[app, wid],
    buildConfigurationList=configs("p", {"SDKROOT": "iphoneos", "IPHONEOS_DEPLOYMENT_TARGET": "18.0", "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES"}, base=True))
os.makedirs("Vorleser.xcodeproj", exist_ok=True)
open("Vorleser.xcodeproj/project.pbxproj", "w").write("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n" + "\n".join(o) + f"\n\t}};\n\trootObject = {proj};\n}}\n")
print("wrote ios/Vorleser.xcodeproj")

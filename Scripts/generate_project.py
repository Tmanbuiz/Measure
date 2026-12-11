#!/usr/bin/env python3
"""Generate a dependency-free Xcode project for WianTribe Measure.

The project is generated in CI (there is no Mac in the loop), so it is not committed. Every Swift file
under Sources/ is compiled into the one app target.
"""
import hashlib
import json
import pathlib
import plistlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
APP = "WianTribeMeasure"
BUNDLE_ID = "com.wiantribe.measure"
DISPLAY_NAME = "WianTribe Measure"


class Ref(str):
    pass


objects = {}


def identifier(label):
    return Ref(hashlib.sha1(label.encode()).hexdigest()[:24].upper())


def add(label, isa, **values):
    key = identifier(label)
    objects[key] = {"isa": isa, **values}
    return key


def encode(value, indent=0):
    space = "\t" * indent
    if isinstance(value, Ref):
        return str(value)
    if isinstance(value, dict):
        rows = [f"{space}\t{encode(k)} = {encode(v, indent + 1)};" for k, v in value.items()]
        return "{\n" + "\n".join(rows) + "\n" + space + "}"
    if isinstance(value, list):
        return "(\n" + "\n".join(f"{space}\t{encode(v, indent + 1)}," for v in value) + "\n" + space + ")"
    if isinstance(value, int):
        return str(value)
    return json.dumps(str(value), ensure_ascii=False)


def write_plist(name, value):
    path = ROOT / "Configuration" / name
    path.parent.mkdir(exist_ok=True)
    path.write_bytes(plistlib.dumps(value, sort_keys=False))


write_plist("App-Info.plist", {
    "CFBundleDevelopmentRegion": "en",
    "CFBundleLocalizations": ["en", "fr"],
    "CFBundleDisplayName": DISPLAY_NAME,
    "CFBundleExecutable": "$(EXECUTABLE_NAME)",
    "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleName": "$(PRODUCT_NAME)",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "$(MARKETING_VERSION)",
    "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
    "ITSAppUsesNonExemptEncryption": False,
    "LSRequiresIPhoneOS": True,
    "NSCameraUsageDescription": "WianTribe Measure uses the camera and LiDAR sensor to measure lengths, windows and rooms. Nothing leaves your iPhone.",
    "NSPhotoLibraryAddUsageDescription": "Lets you save photos of your measurements to your photo library.",
    "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": False},
    "UILaunchScreen": {},
    "UIRequiredDeviceCapabilities": ["arkit"],
    "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
})
write_plist("PrivacyInfo.xcprivacy", {
    "NSPrivacyTracking": False,
    "NSPrivacyTrackingDomains": [],
    "NSPrivacyCollectedDataTypes": [],
    "NSPrivacyAccessedAPITypes": [
        {"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
         "NSPrivacyAccessedAPITypeReasons": ["CA92.1"]}
    ],
})

project_id = identifier("project")
app_id = identifier("target-app")
swift_files = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "Sources").rglob("*.swift"))
resources = ["Sources/App/Assets.xcassets", "Configuration/PrivacyInfo.xcprivacy"]
all_paths = swift_files + resources + ["Configuration/App-Info.plist"]

file_types = {".swift": "sourcecode.swift", ".plist": "text.plist.xml", ".xcprivacy": "text.xml",
              ".xcassets": "folder.assetcatalog", ".strings": "text.plist.strings",
              ".stringsdict": "text.plist.stringsdict"}
refs = {}
for path in all_paths:
    refs[path] = add("file-" + path, "PBXFileReference", lastKnownFileType=file_types[pathlib.Path(path).suffix],
                     path=path, sourceTree="<group>")

# Translations: Sources/App/Localization/<language>.lproj/ holds Localizable.strings, Localizable.stringsdict
# (plurals) and InfoPlist.strings (permission texts). Each file name becomes one group with a copy per language.
localization_dir = ROOT / "Sources/App/Localization"
languages = sorted(p.stem for p in localization_dir.glob("*.lproj"))
localized_names = sorted({f.name for p in localization_dir.glob("*.lproj") for f in p.iterdir() if f.is_file()})
for name in localized_names:
    children = []
    for language in languages:
        path = f"Sources/App/Localization/{language}.lproj/{name}"
        if (ROOT / path).exists():
            children.append(add("file-" + path, "PBXFileReference", lastKnownFileType=file_types[pathlib.Path(name).suffix],
                                name=language, path=path, sourceTree="<group>"))
    refs[name] = add("variant-" + name, "PBXVariantGroup", children=children, name=name, sourceTree="<group>")
    resources.append(name)

app_product = add("product-app", "PBXFileReference", explicitFileType="wrapper.application", includeInIndex=0,
                  path=f"{APP}.app", sourceTree="BUILT_PRODUCTS_DIR")
products = add("products", "PBXGroup", children=[app_product], name="Products", sourceTree="<group>")
main_group = add("main-group", "PBXGroup", children=list(refs.values()) + [products], sourceTree="<group>")


def phase(label, isa, paths):
    files = [add(label + "-" + path, "PBXBuildFile", fileRef=refs[path]) for path in paths]
    return add(label, isa, buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0)


sources = phase("app-sources", "PBXSourcesBuildPhase", swift_files)
frameworks = phase("app-frameworks", "PBXFrameworksBuildPhase", [])
bundle_resources = phase("app-resources", "PBXResourcesBuildPhase", resources)

project_settings = {
    "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
    "SDKROOT": "iphoneos", "SWIFT_VERSION": "5.0", "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES", "GCC_C_LANGUAGE_STANDARD": "gnu17",
}


def configurations(label, settings):
    configs = []
    for name in ["Debug", "Release"]:
        build = {**settings,
                 "SWIFT_OPTIMIZATION_LEVEL": "-Onone" if name == "Debug" else "-O",
                 "SWIFT_COMPILATION_MODE": "singlefile" if name == "Debug" else "wholemodule",
                 "DEBUG_INFORMATION_FORMAT": "dwarf" if name == "Debug" else "dwarf-with-dsym"}
        if name == "Debug":
            build.update({"SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG", "ENABLE_TESTABILITY": "YES"})
        configs.append(add(label + "-" + name, "XCBuildConfiguration", buildSettings=build, name=name))
    return add(label + "-config-list", "XCConfigurationList", buildConfigurations=configs,
               defaultConfigurationIsVisible=0, defaultConfigurationName="Release")


project_configs = configurations("project", project_settings)
app_configs = configurations("app", {
    "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "MARKETING_VERSION": "1.0",
    "TARGETED_DEVICE_FAMILY": "1", "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator", "SUPPORTS_MACCATALYST": "NO",
    "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO", "SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "GENERATE_INFOPLIST_FILE": "NO", "INFOPLIST_FILE": "Configuration/App-Info.plist",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID, "PRODUCT_NAME": "$(TARGET_NAME)",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
})
add("target-app", "PBXNativeTarget", buildConfigurationList=app_configs,
    buildPhases=[sources, frameworks, bundle_resources], buildRules=[], dependencies=[], name=APP,
    productName=APP, productReference=app_product, productType="com.apple.product-type.application")
add("project", "PBXProject", attributes={"LastUpgradeCheck": "1600", "TargetAttributes": {app_id: {"CreatedOnToolsVersion": "16.0"}}},
    buildConfigurationList=project_configs, compatibilityVersion="Xcode 14.0", developmentRegion="en",
    hasScannedForEncodings=0, knownRegions=sorted(set(languages) | {"en"}) + ["Base"], mainGroup=main_group, productRefGroup=products,
    projectDirPath="", projectRoot="", targets=[app_id])

project = ROOT / f"{APP}.xcodeproj"
project.mkdir(exist_ok=True)
(project / "project.pbxproj").write_text("// !$*UTF8*$!\n" + encode({
    "archiveVersion": 1, "classes": {}, "objectVersion": 56, "objects": objects, "rootObject": project_id}) + "\n")
schemes = project / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)
buildable = (f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_id}" '
             f'BuildableName="{APP}.app" BlueprintName="{APP}" ReferencedContainer="container:{APP}.xcodeproj"/>')
(schemes / f"{APP}.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildable}</BuildActionEntry></BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildable}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildable}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
print(f"Generated {APP}.xcodeproj with {len(swift_files)} Swift files")

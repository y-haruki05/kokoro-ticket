#!/usr/bin/env python3
"""ビルド済みDebugアプリをインストールし、認証キーボードのUIテストを実行する。

例: python3 Tests/run-authentication-ui-tests.py --device SIMULATOR_UUID --app /path/to/kokoro-ticket.app
ソフトウェアキーボードを有効にして実行する。アプリのプロジェクト・署名設定は変更しない。
"""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

PROJECT = '// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\nA00000000000000000000001 = {isa = PBXProject; buildConfigurationList = A00000000000000000000002; compatibilityVersion = "Xcode 14.0"; mainGroup = A00000000000000000000003; productRefGroup = A00000000000000000000004; projectDirPath = ""; targets = (A00000000000000000000005); };\nA00000000000000000000002 = {isa = XCConfigurationList; buildConfigurations = (A00000000000000000000006); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };\nA00000000000000000000003 = {isa = PBXGroup; children = (A00000000000000000000007, A00000000000000000000004); sourceTree = "<group>"; };\nA00000000000000000000004 = {isa = PBXGroup; children = (A00000000000000000000008); name = Products; sourceTree = "<group>"; };\nA00000000000000000000005 = {isa = PBXNativeTarget; buildConfigurationList = A00000000000000000000009; buildPhases = (A00000000000000000000010, A00000000000000000000011); buildRules = (); dependencies = (); name = KeyboardUITests; productName = KeyboardUITests; productReference = A00000000000000000000008; productType = "com.apple.product-type.bundle.ui-testing"; };\nA00000000000000000000006 = {isa = XCBuildConfiguration; buildSettings = {SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; }; name = Debug; };\nA00000000000000000000007 = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = __TEST_SOURCE__; sourceTree = "<absolute>"; };\nA00000000000000000000008 = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = KeyboardUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };\nA00000000000000000000009 = {isa = XCConfigurationList; buildConfigurations = (A00000000000000000000012); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; };\nA00000000000000000000010 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (A00000000000000000000013); runOnlyForDeploymentPostprocessing = 0; };\nA00000000000000000000011 = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };\nA00000000000000000000012 = {isa = XCBuildConfiguration; buildSettings = {PRODUCT_BUNDLE_IDENTIFIER = "dev.kokoro.auth76.keyboardtests"; PRODUCT_NAME = "$(TARGET_NAME)"; GENERATE_INFOPLIST_FILE = YES; SWIFT_VERSION = 5.0; TARGETED_DEVICE_FAMILY = "1,2"; ENABLE_TESTING_SEARCH_PATHS = YES; ALWAYS_SEARCH_USER_PATHS = NO; COPY_PHASE_STRIP = NO; SWIFT_OPTIMIZATION_LEVEL = "-Onone"; CODE_SIGNING_ALLOWED = NO; }; name = Debug; };\nA00000000000000000000013 = {isa = PBXBuildFile; fileRef = A00000000000000000000007; };\n}; rootObject = A00000000000000000000001; }\n'
SCHEME = '<?xml version="1.0" encoding="UTF-8"?>\n<Scheme LastUpgradeVersion="1620" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="A00000000000000000000005" BuildableName="KeyboardUITests.xctest" BlueprintName="KeyboardUITests" ReferencedContainer="container:KeyboardUITests.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="A00000000000000000000005" BuildableName="KeyboardUITests.xctest" BlueprintName="KeyboardUITests" ReferencedContainer="container:KeyboardUITests.xcodeproj"/></TestableReference></Testables></TestAction></Scheme>'


def run(*args):
    subprocess.run(args, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", required=True, help="Simulator UUID")
    parser.add_argument("--app", required=True, type=Path, help="ビルド済みDebugアプリ")
    parser.add_argument("--output", type=Path, help="成果物の出力先（新しいディレクトリ）")
    args = parser.parse_args()
    if not args.app.is_dir():
        parser.error("--appにビルド済み.appのパスを指定してください")
    output = args.output or Path(tempfile.mkdtemp(prefix="auth76-keyboard-ui-"))
    output.mkdir(parents=True, exist_ok=True)
    project = output / "KeyboardUITests.xcodeproj"
    scheme_dir = project / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    source = Path(__file__).resolve().with_name("AuthenticationKeyboardUITests.swift")
    project.joinpath("project.pbxproj").write_text(
        PROJECT.replace("__TEST_SOURCE__", json.dumps(str(source), ensure_ascii=False)), encoding="utf-8"
    )
    scheme_dir.joinpath("KeyboardUITests.xcscheme").write_text(SCHEME, encoding="utf-8")
    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "--json"]))
    device = next((item for items in devices["devices"].values() for item in items if item["udid"] == args.device), None)
    if device is None:
        parser.error("指定したSimulatorが見つかりません")
    if device["state"] != "Booted":
        run("xcrun", "simctl", "boot", args.device)
    run("xcrun", "simctl", "bootstatus", args.device, "-b")
    run("xcrun", "simctl", "install", args.device, str(args.app.resolve()))
    run("xcodebuild", "-project", str(project), "-scheme", "KeyboardUITests",
        "-destination", "platform=iOS Simulator,id=" + args.device,
        "-parallel-testing-enabled", "NO", "-derivedDataPath", str(output / "build"),
        "-resultBundlePath", str(output / "results.xcresult"), "test")
    print("UIテストとスクリーンショット:", output / "results.xcresult")


if __name__ == "__main__":
    main()

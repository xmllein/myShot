#!/usr/bin/env python3
"""
Generate a ready-to-archive Xcode project (myShotMAS.xcodeproj) for Mac App Store submission.

Why use this project?
Opening myShotMAS.xcodeproj in Xcode lets Xcode automatically manage Apple Distribution
certificates, Mac Installer Distribution certificates, and Mac App Store Provisioning Profiles,
then archive and upload to App Store Connect in one click (Product -> Archive -> Distribute App).

Usage:
  python3 scripts/generate-mas-xcodeproj.py
  python3 scripts/generate-mas-xcodeproj.py --team-id 7F93YE92J7 --bundle-id io.myshot.app
  open myShotMAS.xcodeproj
"""

from __future__ import annotations

import argparse
import hashlib
import os
import plistlib
from pathlib import Path


def stable_id(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def escape_pbx(value: str) -> str:
    if value and all(c.isalnum() or c in "._/+" for c in value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def generate_project(root: Path, project_name: str, team_id: str, bundle_id: str, marketing_version: str, build_number: str) -> Path:
    proj_dir = root / f"{project_name}.xcodeproj"
    pbx_path = proj_dir / "project.pbxproj"
    schemes_dir = proj_dir / "xcshareddata" / "xcschemes"
    schemes_dir.mkdir(parents=True, exist_ok=True)

    sources_dir = root / "Sources" / "MyShotApp"
    swift_files = sorted(
        p.relative_to(root).as_posix()
        for p in sources_dir.rglob("*.swift")
    )
    if not swift_files:
        raise RuntimeError(f"No Swift source files found under {sources_dir}")

    # Localization variant groups
    lproj_dirs = sorted(
        p.name for p in (root / "assets" / "macos").iterdir()
        if p.is_dir() and p.name.endswith(".lproj")
    )
    strings_by_name: dict[str, list[tuple[str, str]]] = {}
    for lproj in lproj_dirs:
        lang = lproj[:-len(".lproj")]
        for f in sorted((root / "assets" / "macos" / lproj).glob("*.strings")):
            rel = f.relative_to(root).as_posix()
            strings_by_name.setdefault(f.name, []).append((lang, rel))

    # Fixed object IDs
    root_obj_id = stable_id("project-root")
    main_group_id = stable_id("main-group")
    sources_group_id = stable_id("sources-group")
    resources_group_id = stable_id("resources-group")
    products_group_id = stable_id("products-group")
    frameworks_group_id = stable_id("frameworks-group")

    target_id = stable_id("target-mas")
    product_ref_id = stable_id("product-app")
    sources_phase_id = stable_id("phase-sources")
    frameworks_phase_id = stable_id("phase-frameworks")
    resources_phase_id = stable_id("phase-resources")

    proj_cfg_list_id = stable_id("proj-cfg-list")
    proj_debug_cfg_id = stable_id("proj-cfg-debug")
    proj_release_cfg_id = stable_id("proj-cfg-release")
    target_cfg_list_id = stable_id("target-cfg-list")
    target_debug_cfg_id = stable_id("target-cfg-debug")
    target_release_cfg_id = stable_id("target-cfg-release")

    info_plist_ref_id = stable_id("ref-info-plist")
    entitlements_ref_id = stable_id("ref-mas-entitlements")
    xcassets_ref_id = stable_id("ref-xcassets")
    xcassets_build_id = stable_id("build-xcassets")
    icns_ref_id = stable_id("ref-icns")
    icns_build_id = stable_id("build-icns")

    build_files: list[str] = []
    file_refs: list[str] = []
    variant_groups: list[str] = []
    source_build_ids: list[str] = []
    resource_build_ids: list[str] = []

    # Swift source files
    swift_ref_ids: list[str] = []
    for rel in swift_files:
        ref_id = stable_id(f"ref:{rel}")
        bf_id = stable_id(f"build:{rel}")
        swift_ref_ids.append(ref_id)
        source_build_ids.append(bf_id)
        name = Path(rel).name
        file_refs.append(
            f'\t\t{ref_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = {escape_pbx(name)}; path = {escape_pbx(rel)}; sourceTree = "<group>"; }};'
        )
        build_files.append(
            f'\t\t{bf_id} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {name} */; }};'
        )

    # Info.plist, entitlements, Assets.xcassets, AppIcon.icns
    file_refs.append(
        f'\t\t{product_ref_id} /* myShot.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = myShot.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{info_plist_ref_id} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = Info.plist; path = assets/macos/Info.plist; sourceTree = "<group>"; }};'
    )
    file_refs.append(
        f'\t\t{entitlements_ref_id} /* myShot.mas.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; name = myShot.mas.entitlements; path = assets/macos/myShot.mas.entitlements; sourceTree = "<group>"; }};'
    )
    file_refs.append(
        f'\t\t{xcassets_ref_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = Assets.xcassets; path = assets/macos/Assets.xcassets; sourceTree = "<group>"; }};'
    )
    build_files.append(
        f'\t\t{xcassets_build_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {xcassets_ref_id} /* Assets.xcassets */; }};'
    )
    resource_build_ids.append(xcassets_build_id)

    file_refs.append(
        f'\t\t{icns_ref_id} /* AppIcon.icns */ = {{isa = PBXFileReference; lastKnownFileType = image.icns; name = AppIcon.icns; path = assets/macos/AppIcon.icns; sourceTree = "<group>"; }};'
    )
    build_files.append(
        f'\t\t{icns_build_id} /* AppIcon.icns in Resources */ = {{isa = PBXBuildFile; fileRef = {icns_ref_id} /* AppIcon.icns */; }};'
    )
    resource_build_ids.append(icns_build_id)

    # Localized .strings variant groups
    resource_group_children = [info_plist_ref_id, entitlements_ref_id, xcassets_ref_id, icns_ref_id]
    for strings_name, entries in sorted(strings_by_name.items()):
        vg_id = stable_id(f"vg:{strings_name}")
        vg_bf_id = stable_id(f"build-vg:{strings_name}")
        resource_group_children.append(vg_id)
        resource_build_ids.append(vg_bf_id)
        build_files.append(
            f'\t\t{vg_bf_id} /* {strings_name} in Resources */ = {{isa = PBXBuildFile; fileRef = {vg_id} /* {strings_name} */; }};'
        )
        child_lines = []
        for lang, rel in entries:
            s_ref_id = stable_id(f"ref:{rel}")
            file_refs.append(
                f'\t\t{s_ref_id} /* {lang} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = {escape_pbx(lang)}; path = {escape_pbx(rel)}; sourceTree = "<group>"; }};'
            )
            child_lines.append(f"\t\t\t\t{s_ref_id} /* {lang} */,")
        variant_groups.append(
            "\n".join([
                f"\t\t{vg_id} /* {strings_name} */ = {{",
                "\t\t\tisa = PBXVariantGroup;",
                "\t\t\tchildren = (",
                *child_lines,
                "\t\t\t);",
                f"\t\t\tname = {escape_pbx(strings_name)};",
                '\t\t\tsourceTree = "<group>";',
                "\t\t};",
            ])
        )

    # Linked Apple frameworks
    frameworks = [
        "AppKit",
        "SwiftUI",
        "ScreenCaptureKit",
        "AVFoundation",
        "AVKit",
        "CoreMedia",
        "CoreImage",
        "CoreGraphics",
        "Carbon",
        "UniformTypeIdentifiers",
        "Vision",
        "AppIntents",
    ]
    framework_ref_ids: list[str] = []
    framework_build_ids: list[str] = []
    for fw in frameworks:
        fw_ref = stable_id(f"fw-ref:{fw}")
        fw_bf = stable_id(f"fw-build:{fw}")
        framework_ref_ids.append(fw_ref)
        framework_build_ids.append(fw_bf)
        file_refs.append(
            f'\t\t{fw_ref} /* {fw}.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = {fw}.framework; path = System/Library/Frameworks/{fw}.framework; sourceTree = SDKROOT; }};'
        )
        build_files.append(
            f'\t\t{fw_bf} /* {fw}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fw_ref} /* {fw}.framework */; }};'
        )

    known_regions = ",\n".join(f"\t\t\t\t{escape_pbx(r)}" for r in ["en", "zh-Hans", "zh-Hant", "Base"])

    def format_settings(settings: dict[str, str | list[str]]) -> str:
        lines = []
        for k in sorted(settings.keys()):
            v = settings[k]
            if isinstance(v, list):
                items = "\n".join(f"\t\t\t\t\t{escape_pbx(item)}," for item in v)
                lines.append(f"\t\t\t\t{k} = (\n{items}\n\t\t\t\t);")
            else:
                lines.append(f"\t\t\t\t{k} = {escape_pbx(v)};")
        return "\n".join(lines)

    common_project_settings = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "COMBINE_HIDPI_IMAGES": "YES",
        "ENABLE_HARDENED_RUNTIME": "YES",
        "MACOSX_DEPLOYMENT_TARGET": "13.0",
        "SDKROOT": "macosx",
        "SWIFT_VERSION": "5.0",
    }
    debug_project_settings = {
        **common_project_settings,
        "DEBUG_INFORMATION_FORMAT": "dwarf",
        "GCC_OPTIMIZATION_LEVEL": "0",
        "ONLY_ACTIVE_ARCH": "YES",
        "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    }
    release_project_settings = {
        **common_project_settings,
        "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
        "ONLY_ACTIVE_ARCH": "NO",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL": "-O",
    }

    common_target_settings = {
        "ARCHS": "$(ARCHS_STANDARD)",
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "CODE_SIGN_ENTITLEMENTS": "assets/macos/myShot.mas.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": build_number,
        "DEVELOPMENT_TEAM": team_id,
        "ENABLE_APP_SANDBOX": "YES",
        "ENABLE_USER_SELECTED_FILES": "readwrite",
        "EXECUTABLE_NAME": "myshot",
        "INFOPLIST_FILE": "assets/macos/Info.plist",
        "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.productivity",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks"],
        "MARKETING_VERSION": marketing_version,
        "PRODUCT_BUNDLE_IDENTIFIER": bundle_id,
        "PRODUCT_MODULE_NAME": "MyShotApp",
        "PRODUCT_NAME": "myShot",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": ["$(inherited)", "APP_STORE"],
    }
    debug_target_settings = {
        **common_target_settings,
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": ["$(inherited)", "DEBUG", "APP_STORE"],
    }
    release_target_settings = {
        **common_target_settings,
    }

    build_files_block = "\n".join(build_files)
    file_refs_block = "\n".join(file_refs)
    framework_build_block = "\n".join(f"\t\t\t\t{bid}," for bid in framework_build_ids)
    swift_ref_block = "\n".join(f"\t\t\t\t{rid}," for rid in swift_ref_ids)
    resource_group_block = "\n".join(f"\t\t\t\t{rid}," for rid in resource_group_children)
    framework_ref_block = "\n".join(f"\t\t\t\t{rid}," for rid in framework_ref_ids)
    resource_build_block = "\n".join(f"\t\t\t\t{bid}," for bid in resource_build_ids)
    source_build_block = "\n".join(f"\t\t\t\t{bid}," for bid in source_build_ids)
    variant_groups_block = "\n".join(variant_groups)

    pbx_content = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{build_files_block}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_refs_block}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{frameworks_phase_id} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{framework_build_block}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{main_group_id} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{sources_group_id} /* Sources */,
\t\t\t\t{resources_group_id} /* Resources */,
\t\t\t\t{frameworks_group_id} /* Frameworks */,
\t\t\t\t{products_group_id} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{sources_group_id} /* Sources */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{swift_ref_block}
\t\t\t);
\t\t\tname = Sources;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{resources_group_id} /* Resources */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{resource_group_block}
\t\t\t);
\t\t\tname = Resources;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{frameworks_group_id} /* Frameworks */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{framework_ref_block}
\t\t\t);
\t\t\tname = Frameworks;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{products_group_id} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{product_ref_id} /* myShot.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{target_id} /* myShotMAS */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {target_cfg_list_id} /* Build configuration list for PBXNativeTarget "myShotMAS" */;
\t\t\tbuildPhases = (
\t\t\t\t{sources_phase_id} /* Sources */,
\t\t\t\t{frameworks_phase_id} /* Frameworks */,
\t\t\t\t{resources_phase_id} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = myShotMAS;
\t\t\tproductName = myShot;
\t\t\tproductReference = {product_ref_id} /* myShot.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{root_obj_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {proj_cfg_list_id} /* Build configuration list for PBXProject "{project_name}" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = zh_CN;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
{known_regions}
\t\t\t);
\t\t\tmainGroup = {main_group_id};
\t\t\tproductRefGroup = {products_group_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{target_id} /* myShotMAS */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{resources_phase_id} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{resource_build_block}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{sources_phase_id} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{source_build_block}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXVariantGroup section */
{variant_groups_block}
/* End PBXVariantGroup section */

/* Begin XCBuildConfiguration section */
\t\t{proj_debug_cfg_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{format_settings(debug_project_settings)}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{proj_release_cfg_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{format_settings(release_project_settings)}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{target_debug_cfg_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{format_settings(debug_target_settings)}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{target_release_cfg_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{format_settings(release_target_settings)}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{proj_cfg_list_id} /* Build configuration list for PBXProject "{project_name}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{proj_debug_cfg_id} /* Debug */,
\t\t\t\t{proj_release_cfg_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{target_cfg_list_id} /* Build configuration list for PBXNativeTarget "myShotMAS" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{target_debug_cfg_id} /* Debug */,
\t\t\t\t{target_release_cfg_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {root_obj_id} /* Project object */;
}}
"""

    pbx_path.write_text(pbx_content, encoding="utf-8")

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "myShot.app"
               BlueprintName = "myShotMAS"
               ReferencedContainer = "container:{project_name}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "myShot.app"
            BlueprintName = "myShotMAS"
            ReferencedContainer = "container:{project_name}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (schemes_dir / "myShotMAS.xcscheme").write_text(scheme_xml, encoding="utf-8")
    return proj_dir


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    plist_path = root / "assets" / "macos" / "Info.plist"
    with plist_path.open("rb") as f:
        info = plistlib.load(f)

    parser = argparse.ArgumentParser(description="Generate myShotMAS.xcodeproj for Mac App Store builds.")
    parser.add_argument("--project-name", default="myShotMAS")
    parser.add_argument("--team-id", default=os.environ.get("MYSHOT_TEAM_ID", "7F93YE92J7"))
    parser.add_argument("--bundle-id", default=os.environ.get("MYSHOT_BUNDLE_ID", info.get("CFBundleIdentifier", "io.myshot.app")))
    parser.add_argument("--version", default=os.environ.get("MYSHOT_VERSION", info.get("CFBundleShortVersionString", "1.0.7")))
    parser.add_argument("--build", default=os.environ.get("MYSHOT_BUILD_NUMBER", str(info.get("CFBundleVersion", "12"))))
    args = parser.parse_args()

    proj_dir = generate_project(
        root=root,
        project_name=args.project_name,
        team_id=args.team_id,
        bundle_id=args.bundle_id,
        marketing_version=args.version.lstrip("v"),
        build_number=str(args.build),
    )
    print(f"Generated {proj_dir}")
    print(f"  Team ID:   {args.team_id}")
    print(f"  Bundle ID: {args.bundle_id}")
    print(f"  Version:   {args.version.lstrip('v')} ({args.build})")
    print(f"Next: open {proj_dir.name} -> Product -> Archive -> Distribute App -> App Store Connect")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Deterministic, dependency-free generation of the checked-in Xcode project."""
from pathlib import Path
import hashlib
import plistlib
root=Path(__file__).resolve().parent.parent
objects={}
def ident(s): return hashlib.sha1(s.encode()).hexdigest()[:24].upper()
def add(key,body):
 i=ident(key);objects[i]=body;return i
sources=[];refs=[]
for p in sorted((root/'Sources').rglob('*.swift')):
 path=str(p.relative_to(root));ref=add(path,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = SOURCE_ROOT;');refs.append(ref)
 sources.append(add('build'+path,f'isa = PBXBuildFile; fileRef = {ref};'))
resources=[]
for name,kind in [('Resources/Assets.xcassets','folder.assetcatalog'),('Resources/en.lproj','folder'),('Resources/de.lproj','folder')]:
 ref=add(name,f'isa = PBXFileReference; lastKnownFileType = {kind}; path = "{name}"; sourceTree = SOURCE_ROOT;');refs.append(ref);resources.append(add('build'+name,f'isa = PBXBuildFile; fileRef = {ref};'))
product=add('product','isa = PBXFileReference; explicitFileType = wrapper.application; path = ChapterSplit.app; sourceTree = BUILT_PRODUCTS_DIR;')
group=add('main','isa = PBXGroup; children = ('+','.join(refs+[product])+'); sourceTree = "<group>";')
src=add('sources','isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('+','.join(sources)+'); runOnlyForDeploymentPostprocessing = 0;')
res=add('resources','isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ('+','.join(resources)+'); runOnlyForDeploymentPostprocessing = 0;')
configs=[]
for mode in ['Debug','Release']:
 settings={'PRODUCT_NAME':'ChapterSplit','PRODUCT_BUNDLE_IDENTIFIER':'de.chaptersplit.app','MACOSX_DEPLOYMENT_TARGET':'14.0','SWIFT_VERSION':'5.0','INFOPLIST_FILE':'Resources/Info.plist','CODE_SIGN_STYLE':'Automatic','ENABLE_APP_SANDBOX':'NO','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode=='Debug' else '-O','CLANG_ENABLE_MODULES':'YES','SDKROOT':'macosx','ARCHS':'$(ARCHS_STANDARD)','ONLY_ACTIVE_ARCH':'YES' if mode=='Debug' else 'NO','LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/../Frameworks'}
 configs.append(add(mode,'isa = XCBuildConfiguration; name = '+mode+'; buildSettings = {'+''.join(f'{k} = "{v}";' for k,v in settings.items())+'};'))
cl=add('configlist','isa = XCConfigurationList; buildConfigurations = ('+','.join(configs)+'); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
target=add('target',f'isa = PBXNativeTarget; buildConfigurationList = {cl}; buildPhases = ({src},{res}); buildRules = (); dependencies = (); name = ChapterSplit; productName = ChapterSplit; productReference = {product}; productType = "com.apple.product-type.application";')
proj=add('project',f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2630; }}; buildConfigurationList = {cl}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en,de,Base); mainGroup = {group}; projectDirPath = ""; projectRoot = ""; targets = ({target});')
folder=root/'ChapterSplit.xcodeproj';folder.mkdir(exist_ok=True)
(folder/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+''.join(f'{k} = {{ {v} }};\n' for k,v in objects.items())+'}; rootObject = '+proj+'; }\n')
scheme=folder/'xcshareddata/xcschemes';scheme.mkdir(parents=True,exist_ok=True)
(scheme/'ChapterSplit.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2630" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="ChapterSplit.app" BlueprintName="ChapterSplit" ReferencedContainer="container:ChapterSplit.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction><LaunchAction buildConfiguration="Debug" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="ChapterSplit.app" BlueprintName="ChapterSplit" ReferencedContainer="container:ChapterSplit.xcodeproj"/></BuildableProductRunnable></LaunchAction><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>''')

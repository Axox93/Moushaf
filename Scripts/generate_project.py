"""Deterministic Xcode project generator, Python 3 standard library only."""
from pathlib import Path
import hashlib
import json
ROOT=Path(__file__).resolve().parents[1]
def uid(name):return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def quote(value): return '"'+str(value).replace('\\','\\\\').replace('"','\\"')+'"'
objects=[]
def obj(name,isa,body):
    objects.append(f'{uid(name)} /* {name} */ = {{isa = {isa}; {body} }};')
    return uid(name)
def ids(values):return '('+','.join(uid(v) for v in values)+',)'
sources=sorted(str(p.relative_to(ROOT)).replace('\\','/') for p in (ROOT/'Moushaf').rglob('*.swift'))
tests=sorted(str(p.relative_to(ROOT)).replace('\\','/') for p in (ROOT/'MoushafTests').glob('*.swift'))
uitests=sorted(str(p.relative_to(ROOT)).replace('\\','/') for p in (ROOT/'MoushafUITests').glob('*.swift'))
for path in sources+tests+uitests+["TilawaWidget/Widget.swift"]:
    obj(path,'PBXFileReference',f'lastKnownFileType = sourcecode.swift; path = {quote(path)}; sourceTree = "<group>";')
    obj('build:'+path,'PBXBuildFile',f'fileRef = {uid(path)};')
obj('Corpus','PBXFileReference','lastKnownFileType = folder; path = Moushaf/Resources/Corpus; sourceTree = "<group>";')
obj('build:Corpus','PBXBuildFile',f'fileRef = {uid("Corpus")};')
obj('Library','PBXFileReference','lastKnownFileType = folder; path = Moushaf/Resources/Library; sourceTree = "<group>";')
obj('build:Library','PBXBuildFile',f'fileRef = {uid("Library")};')
obj('Assets','PBXFileReference','lastKnownFileType = folder.assetcatalog; path = Moushaf/Assets.xcassets; sourceTree = "<group>";')
obj('build:Assets','PBXBuildFile',f'fileRef = {uid("Assets")};')
obj('Lottie','XCRemoteSwiftPackageReference','repositoryURL = "https://github.com/airbnb/lottie-spm.git"; requirement = {kind = revision; revision = 04f2fd18cc9404a0a0917265a449002674f24ec9; };')
obj('LottieProduct','XCSwiftPackageProductDependency',f'package = {uid("Lottie")}; productName = Lottie;')
obj('LottieFramework','PBXBuildFile',f'productRef = {uid("LottieProduct")};')
obj('SDK','XCRemoteSwiftPackageReference','repositoryURL = "https://github.com/yazinsai/tilawa"; requirement = {kind = revision; revision = 303064c98f3e0035a935f7eb7883effc75db336b; };')
obj('SDKProduct','XCSwiftPackageProductDependency',f'package = {uid("SDK")}; productName = Tilawa;')
obj('SDKFramework','PBXBuildFile',f'productRef = {uid("SDKProduct")};')
obj('AppProduct','PBXFileReference','explicitFileType = wrapper.application; path = Moushaf.app; sourceTree = BUILT_PRODUCTS_DIR;')
obj('TestProduct','PBXFileReference','explicitFileType = wrapper.cfbundle; path = MoushafTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
obj('UITestProduct','PBXFileReference','explicitFileType = wrapper.cfbundle; path = MoushafUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
obj('Products','PBXGroup',f'children = {ids(["WidgetProduct","AppProduct","TestProduct","UITestProduct"])}; name = Products; sourceTree = "<group>";')
obj('Root','PBXGroup',f'children = {ids(sources+tests+uitests+["TilawaWidget/Widget.swift"]+["Corpus","Library","Assets","Products"])}; sourceTree = "<group>";')
for name,files in [('WidgetSources',['TilawaWidget/Widget.swift']),('AppSources',sources),('TestSources',tests),('UITestSources',uitests)]:
    obj(name,'PBXSourcesBuildPhase',f'buildActionMask = 2147483647; files = {ids(["build:"+f for f in files])}; runOnlyForDeploymentPostprocessing = 0;')
obj('Resources','PBXResourcesBuildPhase',f'buildActionMask = 2147483647; files = {ids(["build:Corpus","build:Library","build:Assets"])}; runOnlyForDeploymentPostprocessing = 0;')
for name in ['AppFrameworks','TestFrameworks','UITestFrameworks']:
    obj(name,'PBXFrameworksBuildPhase',f'buildActionMask = 2147483647; files = {ids(["SDKFramework","LottieFramework"]) if name=="AppFrameworks" else "()"}; runOnlyForDeploymentPostprocessing = 0;')
obj('TestProxy','PBXContainerItemProxy',f'containerPortal = {uid("Project")}; proxyType = 1; remoteGlobalIDString = {uid("App")}; remoteInfo = Moushaf;')
obj('TestDependency','PBXTargetDependency',f'target = {uid("App")}; targetProxy = {uid("TestProxy")};')
obj('UITestResources','PBXResourcesBuildPhase','buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj('UITestDependency','PBXTargetDependency',f'target = {uid("App")}; targetProxy = {uid("TestProxy")};')
obj('UITests','PBXNativeTarget',f'buildConfigurationList = {uid("UITestsConfigurations")}; buildPhases = {ids(["UITestSources","UITestFrameworks","UITestResources"])}; buildRules = (); dependencies = {ids(["UITestDependency"])}; name = MoushafUITests; productName = MoushafUITests; productReference = {uid("UITestProduct")}; productType = "com.apple.product-type.bundle.ui-testing";')
obj('WidgetProduct','PBXFileReference','explicitFileType = "wrapper.app-extension"; path = TilawaWidget.appex; sourceTree = BUILT_PRODUCTS_DIR;')
obj('WidgetBuild','PBXBuildFile',f'fileRef = {uid("WidgetProduct")}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }};')
obj('WidgetDependency','PBXTargetDependency',f'target = {uid("Widget")};')
obj('EmbedWidget','PBXCopyFilesBuildPhase',f'buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = {ids(["WidgetBuild"])}; name = "Embed Extensions"; runOnlyForDeploymentPostprocessing = 0;')
obj('Widget','PBXNativeTarget',f'buildConfigurationList = {uid("WidgetConfigurations")}; buildPhases = {ids(["WidgetSources"])}; buildRules = (); dependencies = (); name = TilawaWidget; productName = TilawaWidget; productReference = {uid("WidgetProduct")}; productType = "com.apple.product-type.app-extension";')
obj('App','PBXNativeTarget' ,f'buildConfigurationList = {uid("AppConfigurations")}; buildPhases = {ids(["AppSources","AppFrameworks","Resources","EmbedWidget"])}; buildRules = (); dependencies = {ids(["WidgetDependency"])}; packageProductDependencies = {ids(["SDKProduct","LottieProduct"])}; name = Moushaf; productName = Moushaf; productReference = {uid("AppProduct")}; productType = "com.apple.product-type.application";')
obj('Tests','PBXNativeTarget',f'buildConfigurationList = {uid("TestsConfigurations")}; buildPhases = {ids(["TestSources","TestFrameworks"])}; buildRules = (); dependencies = {ids(["TestDependency"])}; name = MoushafTests; productName = MoushafTests; productReference = {uid("TestProduct")}; productType = "com.apple.product-type.bundle.unit-test";')
common={'IPHONEOS_DEPLOYMENT_TARGET':'17.0','SDKROOT':'iphoneos','SWIFT_VERSION':'5.0','CLANG_ENABLE_MODULES':'YES','CLANG_ENABLE_OBJC_ARC':'YES','SWIFT_STRICT_CONCURRENCY':'targeted','ENABLE_USER_SCRIPT_SANDBOXING':'YES'}
app={'PRODUCT_BUNDLE_IDENTIFIER':'org.moushaf.ios','PRODUCT_NAME':'$(TARGET_NAME)','TARGETED_DEVICE_FAMILY':'1','INFOPLIST_FILE':'Moushaf/Info.plist','GENERATE_INFOPLIST_FILE':'YES','INFOPLIST_KEY_UILaunchScreen_Generation':'YES','INFOPLIST_KEY_UIApplicationSceneManifest_Generation':'YES','CODE_SIGN_STYLE':'Automatic','MARKETING_VERSION':'0.32.0','CURRENT_PROJECT_VERSION':'42','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','SUPPORTS_MACCATALYST':'NO','LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks','SWIFT_EMIT_LOC_STRINGS':'YES'}
test={'PRODUCT_BUNDLE_IDENTIFIER':'org.moushaf.ios.tests','PRODUCT_NAME':'$(TARGET_NAME)','TARGETED_DEVICE_FAMILY':'1','GENERATE_INFOPLIST_FILE':'YES','TEST_HOST':'$(BUILT_PRODUCTS_DIR)/Moushaf.app/Moushaf','BUNDLE_LOADER':'$(TEST_HOST)','CODE_SIGN_STYLE':'Automatic','LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks @loader_path/Frameworks'}
uitest={'PRODUCT_BUNDLE_IDENTIFIER':'org.moushaf.ios.uitests','PRODUCT_NAME':'$(TARGET_NAME)','TARGETED_DEVICE_FAMILY':'1','GENERATE_INFOPLIST_FILE':'YES','CODE_SIGN_STYLE':'Automatic','TEST_TARGET_NAME':'Moushaf'}
widget=dict(test,PRODUCT_BUNDLE_IDENTIFIER='org.moushaf.ios.widget',INFOPLIST_FILE='TilawaWidget/Info.plist',APPLICATION_EXTENSION_API_ONLY='YES',SKIP_INSTALL='YES',MARKETING_VERSION=app['MARKETING_VERSION'],CURRENT_PROJECT_VERSION=app['CURRENT_PROJECT_VERSION'])
for field in ('TEST_HOST','BUNDLE_LOADER'):widget.pop(field)
for scope,settings in [('Widget',widget),('Project',common),('App',app),('Tests',test),('UITests',uitest)]:
    for mode in ['Debug','Release']:
        values=dict(settings)
        if scope=='Project':
            values.update({'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if mode=='Debug' else 'dwarf-with-dsym','ENABLE_TESTABILITY':'YES' if mode=='Debug' else 'NO'})
            if mode=='Debug':values['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG $(inherited)'
        body=' '.join(k+' = '+quote(v)+';' for k,v in values.items())
        obj(scope+mode,'XCBuildConfiguration',f'buildSettings = {{{body}}}; name = {mode};')
    obj(scope+'Configurations','XCConfigurationList',f'buildConfigurations = {ids([scope+"Debug",scope+"Release"])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('Project','PBXProject',f'attributes = {{BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 1600; TargetAttributes = {{{uid("App")} = {{CreatedOnToolsVersion = 16.0; }}; {uid("Tests")} = {{CreatedOnToolsVersion = 16.0; TestTargetID = {uid("App")}; }}; {uid("UITests")} = {{CreatedOnToolsVersion = 16.0; TestTargetID = {uid("App")}; }}; }}; }}; buildConfigurationList = {uid("ProjectConfigurations")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = fr; hasScannedForEncodings = 0; knownRegions = (fr,en,Base); mainGroup = {uid("Root")}; productRefGroup = {uid("Products")}; packageReferences = {ids(["SDK","Lottie"])}; projectDirPath = ""; projectRoot = ""; targets = {ids(["App","Widget","Tests","UITests"])};')
project=ROOT/'Moushaf.xcodeproj';project.mkdir(exist_ok=True)
resolved=project/'project.xcworkspace/xcshareddata/swiftpm/Package.resolved';resolved.parent.mkdir(parents=True,exist_ok=True)
resolved.write_text(json.dumps({'pins':[{'identity':'tilawa','kind':'remoteSourceControl','location':'https://github.com/yazinsai/tilawa','state':{'revision':'303064c98f3e0035a935f7eb7883effc75db336b'}}],'version':2},indent=2)+'\n',encoding='utf-8')
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+'\n}; rootObject = '+uid('Project')+'; }\n',encoding='utf-8')
scheme=project/'xcshareddata/xcschemes';scheme.mkdir(parents=True,exist_ok=True)
appref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("App")}" BuildableName="Moushaf.app" BlueprintName="Moushaf" ReferencedContainer="container:Moushaf.xcodeproj"/>'
testref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("Tests")}" BuildableName="MoushafTests.xctest" BlueprintName="MoushafTests" ReferencedContainer="container:Moushaf.xcodeproj"/>'
uiref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("UITests")}" BuildableName="MoushafUITests.xctest" BlueprintName="MoushafUITests" ReferencedContainer="container:Moushaf.xcodeproj"/>'
(scheme/'Moushaf.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{appref}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{testref}</TestableReference><TestableReference skipped="NO">{uiref}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{appref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''',encoding='utf-8')
print(f'Generated project with {len(sources)} app sources and {len(tests)} test files.')

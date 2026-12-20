#!/usr/bin/env node
import {execFileSync} from 'node:child_process';
import {appendFileSync,cpSync,existsSync,mkdirSync,mkdtempSync,readFileSync,readdirSync,lstatSync,rmSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve,sep} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {tools,chainRepository} from './config.mjs';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';

const root=resolve(import.meta.dirname,'..');
const shared=join(homedir(),'tataku');
const [command,requested='all']=process.argv.slice(2);
const ci=process.env.GITHUB_ACTIONS==='true';
const platforms=requested==='all'?['android','ios']:[requested];
const flutterBin='flutter';
let work,chainSource;

// 登记表与完整链规来自同一公民链检出。 / The registry and complete chain specs share one CitizenChain checkout.
export function cc58Provenance(owner,commit,read=readFileSync){
 if(!/^[0-9a-f]{40}$/u.test(commit))throw Error('公民链提交无效');
 const path='cc58/cc58.json';
 const manifest=read(join(owner,'cc58/Cargo.toml'),'utf8');
 const version=/^version = "([0-9]+\.[0-9]+\.[0-9]+)"$/mu.exec(manifest)?.[1];
 if(!version)throw Error('仓内 CC58 版本无效');
 const bytes=read(join(owner,path));
 if(!Array.isArray(JSON.parse(bytes).registry))throw Error('仓内 CC58 登记表无效');
 return {repository:chainRepository,path,commit,version,registry_sha256:createHash('sha256').update(bytes).digest('hex')};
}

export function bundleChains(project,directory){
 // 原样交付公民链唯一完整JSON。 / Deliver the chain owner's complete original JSON.
 copy(directory,join(project,'assets/chains'));
 const manifest=join(project,'pubspec.yaml');
 const declaration=readFileSync(manifest,'utf8');
 if(!declaration.includes('    - assets/chains/'))throw Error('钱包必须声明唯一完整链规资源');
}

export function prepareSigner(directory=join(work,'signer')){
 mkdirSync(directory,{recursive:true});
 for(const file of ['Cargo.toml','Cargo.lock','lib.rs','sr25519.rs'])copy(join(root,'signing',file),join(directory,file));
 const manifest=join(directory,'Cargo.toml');
 put(manifest,readFileSync(manifest,'utf8').replace(/path = "(\.\.\/\.\.\/citizenchain\/[^"\n]+)"/gu,(_,path)=>'path = '+JSON.stringify(resolve(root,'signing',path))));
 execFileSync('cargo',['+'+tools.rust,'metadata','--locked','--no-deps','--format-version','1','--manifest-path',manifest],{cwd:root,env:process.env,stdio:['ignore','ignore','inherit']});
}
// 同一公民链源码同时提供签名协议和完整链规；不维护SDK来源分支。 / Use the declared chain owner for complete specifications.
function prepareChains(){
 const owner=resolve(root,'../citizenchain'),directory=join(work,'chains');
 if(!existsSync(join(owner,'crates/chains/Cargo.toml')))throw Error('缺少声明的公民链公共链规模块');
 run('cargo',['+'+tools.rust,'run','--locked','--release','--manifest-path',join(owner,'crates/chains/Cargo.toml'),'--bin','chains','--','export',directory]);
 const files=readdirSync(directory).filter(file=>file.endsWith('.json')).sort();
 if(files.length!==195)throw Error('完整链规资源不齐');
 const commit=execFileSync('git',['-C',owner,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
 const provenance=cc58Provenance(owner,commit);
 writeFileSync(join(work,'cc58.json'),JSON.stringify(provenance,null,2)+'\n');
 console.log('CC58 '+JSON.stringify(provenance));
 const receipt={repository:chainRepository,commit,country_count:files.length};
 writeFileSync(join(work,'chains.json'),JSON.stringify(receipt,null,2)+'\n');
 console.log('Complete chains '+JSON.stringify(receipt));chainSource=directory;
}
function run(command,args,env=process.env,cwd=root){execFileSync(command,args,{cwd,env,stdio:'inherit'});}
function put(file,value){mkdirSync(dirname(file),{recursive:true});writeFileSync(file,Array.isArray(value)?value.join(''):value);}
function copy(source,destination){mkdirSync(dirname(destination),{recursive:true});cpSync(source,destination,{recursive:true});}
async function prepare(platform){
 const project=ci?join(work,'project'):join(root,'build',platform);
 mkdirSync(project,{recursive:true});
 // 逐项复制所需输入，绝不把整个检出复制进它自己的构建子目录。 / Copy individual inputs, never the checkout into its own build subdirectory.
 for(const name of ['pubspec.yaml','pubspec.lock','lib','assets/icons'])copy(join(root,name),join(project,name));
 run(flutterBin,['create','--no-pub','--platforms='+platform,'--project-name=citizenwallet','--org=com.crcfrcn','.'],process.env,project);
 for(const name of ['pubspec.yaml','pubspec.lock'])copy(join(root,name),join(project,name));
 bundleChains(project,chainSource);
 const declared=/  citizen_protocol:\n    path: ([^\n]+)/u.exec(readFileSync(join(root,'pubspec.yaml'),'utf8'))?.[1];
 if(!declared)throw Error('钱包缺少公共Dart协议声明');
 const protocol=resolve(root,declared);
 for(const name of ['pubspec.yaml','lib'])copy(join(protocol,name),join(project,'protocol',name));
 const pub=join(project,'pubspec.yaml');writeFileSync(pub,readFileSync(pub,'utf8').replace(/(  citizen_protocol:\n    path:) [^\n]+/u,'$1 protocol'));
 const languageDeclaration=/^  language:\n    path: ([^\n]+)/mu.exec(readFileSync(join(root,'pubspec.yaml'),'utf8'))?.[1];
 if(!languageDeclaration)throw Error('钱包未声明language共享包');
 const languageOwner=resolve(root,languageDeclaration),languageDescriptor=JSON.parse(readFileSync(join(languageOwner,'package.json'),'utf8'));
 if(languageDescriptor.name!=='language')throw Error('language包身份不符');
 const language=await import(pathToFileURL(resolve(languageOwner,languageDescriptor.exports['./prepare'])).href);
 await language.prepareLanguage({source:languageOwner,output:join(project,'language'),flutterRoot:process.env.FLUTTER_ROOT});
 writeFileSync(pub,readFileSync(pub,'utf8').replace(/(^  language:\n    path:) [^\n]+/mu,'$1 language'));
 const lock=join(project,'pubspec.lock'),original=readFileSync(lock,'utf8');
 const records=value=>value.replace(/^  (?:citizen_protocol|language):\n(?: {4}.*\n)*/gm,'').split(/\r?\n/).filter(v=>v.trim()).join('\n');
 run(flutterBin,['pub','get',...(ci?[]:['--offline'])],process.env,project);
 if(records(original)!==records(readFileSync(lock,'utf8')))throw Error('公共协议装配改变其它钱包锁定依赖');

 const files=JSON.parse(readFileSync(join(root,platform,'inputs.json'),'utf8')).files;
 for(const [name,value] of Object.entries(files)){
  let dest=name;
  if(platform==='android'){
   if(name.startsWith('resources/'))dest='app/src/main/res/'+name.slice(10).replace('_','/');
   else if(name==='source/AndroidManifest.xml')dest='app/src/main/AndroidManifest.xml';
   else if(name==='gradle-wrapper.properties')dest='gradle/wrapper/gradle-wrapper.properties';
   else if(name.startsWith('app/'))dest='app/src/test/kotlin/com/crcfrcn/citizenwallet/'+name.slice(4);
  }else{
   if(name.startsWith('config/'))dest='Flutter/'+name.slice(7);
   else if(name.startsWith('source/'))dest='Runner/'+name.slice(7);
   else if(name.startsWith('resources/'))dest='Runner/'+(name.endsWith('.storyboard')?'Base.lproj/':'')+name.slice(10);
   else if(name.startsWith('tests/'))dest='RunnerUITests/'+name.slice(6);
   else if(name.startsWith('project/'))dest={
    'project/Runner.xcscheme':'Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme',
    'project/Runner.xcworkspacedata':'Runner.xcworkspace/contents.xcworkspacedata',
    'project/project.xcworkspacedata':'Runner.xcodeproj/project.xcworkspace/contents.xcworkspacedata',
    'project/citizenwallet_signer.podspec':'signer/citizenwallet_signer.podspec'}[name];
  }
  if(!dest)throw Error('未知工程输入：'+name);
  put(join(project,platform,dest),value);
 }
 if(platform==='android'){
  rmSync(join(project,'android/app/src/main/res/values/styles.xml'),{force:true});
  copy(join(root,'assets/icons/android-foreground.png'),join(project,'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png'));
  copy(join(root,'android/build.gradle.kts'),join(project,'android/app/build.gradle.kts'));
  const settings=join(root,'android/settings.gradle.kts');
  if(ci&&existsSync(settings))copy(settings,join(project,'android/settings.gradle.kts'));
  put(join(project,'android/local.properties'),'sdk.dir='+process.env.ANDROID_HOME+'\nflutter.sdk='+process.env.FLUTTER_ROOT+'\n');
  copy(join(root,'android/main.kt'),join(project,'android/app/src/main/kotlin/com/crcfrcn/citizenwallet/MainActivity.kt'));
 }else{
  for(const [from,to]of [['project.pbxproj','Runner.xcodeproj/project.pbxproj'],['app.swift','Runner/AppDelegate.swift'],['vault.swift','Runner/HardwareSecretvaultPlugin.swift'],['tests.swift','RunnerUITests/WalletUITests.swift']])copy(join(root,'ios',from),join(project,'ios',to));
  if(ci)copy(join(root,'Podfile.lock'),join(project,'ios/Podfile.lock'));
  else{
   const pbx=join(project,'ios/Runner.xcodeproj/project.pbxproj'),localZxing=join(shared,'sources/zxing-cpp-3.1.1');
   if(!existsSync(join(localZxing,'Package.swift')))throw Error('缺少已核对的本地 ZXing Swift Package：'+localZxing);
   put(pbx,readFileSync(pbx,'utf8').replace(/isa = XCRemoteSwiftPackageReference; repositoryURL = "https:\/\/github.com\/zxing-cpp\/zxing-cpp.git"; requirement = \{kind = revision; revision = 287c85df6f961c8efbfb5ffd736cd9457b8b890e;\};/, 'isa = XCLocalSwiftPackageReference; relativePath = '+JSON.stringify(localZxing)+';'));
  }
  const assets=join(project,'ios/build/Assets.xcassets');
  copy(join(project,'ios/Runner/Assets.xcassets'),assets);
  const iconManifest=JSON.parse(readFileSync(join(root,'ios/icons.json'),'utf8'));
  const iconDir=join(assets,'AppIcon.appiconset');mkdirSync(iconDir,{recursive:true});
  for(const image of new Map(iconManifest.images.map(image=>[image.filename,image])).values()){
   const size=String(Math.round(parseFloat(image.size)*parseFloat(image.scale)));run('/usr/bin/sips',['--resampleHeightWidth',size,size,join(root,'assets/icons/app-icon.png'),'--out',join(iconDir,image.filename)]);
  }
  put(join(iconDir,'Contents.json'),JSON.stringify(iconManifest,null,2)+'\n');
 }
 return project;
}
function nativeSigner(platform){
 const target=platform==='ios'?'aarch64-apple-ios':'aarch64-linux-android';
 const env={...process.env,CARGO_TARGET_DIR:ci?process.env.CARGO_TARGET_DIR:join(root,'build/native/rust'),RUSTUP_TOOLCHAIN:tools.rust};
 const args=['+'+tools.rust,'build',...(ci?[]:['--offline']),'--locked','--release','--manifest-path',join(work,'signer/Cargo.toml'),'--target',target];
 if(platform==='android'){
  const ndk=join(process.env.ANDROID_NDK_HOME,'toolchains/llvm/prebuilt/darwin-x86_64/bin');
  const clang=join(ndk,'aarch64-linux-android24-clang');
  Object.assign(env,{CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER:clang,CC_aarch64_linux_android:clang,AR_aarch64_linux_android:join(ndk,'llvm-ar')});
 }else env.SDKROOT=execFileSync('xcrun',['--sdk','iphoneos','--show-sdk-path'],{encoding:'utf8'}).trim();
 run('cargo',args,env);
 const suffix=platform==='ios'?'.a':'.so';
 const lib=join(env.CARGO_TARGET_DIR,target,'release','libcitizenwallet_signer'+suffix);
 return lib;
}
async function build(){try{
 prepareChains();
 prepareSigner();
 const artifacts=[];
 for(const platform of platforms){
  const project=await prepare(platform);
  const signer=nativeSigner(platform);
  const env={...process.env};
  if(platform==='android')env.CITIZENWALLET_NATIVE_ANDROID_DIR=ci?join(work,'native'):join(root,'build/native/android');
  if(platform==='android'){const {mkdirSync,copyFileSync}=await import('node:fs');const abi=join(env.CITIZENWALLET_NATIVE_ANDROID_DIR,'arm64-v8a');mkdirSync(abi,{recursive:true});copyFileSync(signer,join(abi,'libcitizenwallet_signer.so'));}
  else env.CITIZENWALLET_NATIVE_IOS_DIR=dirname(signer);
  if(ci){
   rmSync(join(project,'test'),{recursive:true,force:true});
   copy(join(root,'test'),join(project,'test'));
   put(join(project,'analysis_options.yaml'),'include: package:flutter_lints/flutter.yaml\nanalyzer:\n  exclude:\n    - "**/*.g.dart"\n');
  }
  run(flutterBin,['pub','get','--enforce-lockfile'],env,project);
  if(ci){
   const key=platform==='android'?'CITIZENWALLET_NATIVE_ANDROID_DIR':'CITIZENWALLET_NATIVE_IOS_DIR';
   appendFileSync(process.env.GITHUB_ENV,`${key}=${env[key]}\n`);
   return;
  }
  const dir=join(project,'build');
  run(flutterBin,['build',platform==='ios'?'ios':'apk','--release',...(platform==='ios'?['--no-codesign']:['--target-platform','android-arm64','--build-number',String(Math.floor(Date.now()/1000))])],env,project);
  const artifact=platform==='ios'?join(dir,'ios/iphoneos/Runner.app'):join(dir,'app/outputs/flutter-apk/app-release.apk');
  if(!existsSync(artifact))throw Error(platform+'产物缺失');
  artifacts.push({platform,artifact});

 }
 const {platform,artifact}=artifacts.at(-1);
 const signing=[];
 if(platform==='ios'){
  const walk=dir=>{for(const name of readdirSync(dir)){const file=join(dir,name);if(lstatSync(file).isSymbolicLink())continue;if(lstatSync(file).isDirectory())walk(file);if(/\.(framework|dylib|appex)$/.test(name))signing.push({path:file.slice(artifact.length+1),entitlements:null});}};
  walk(artifact);signing.push({path:'.',entitlements:null});
 }
 const android=process.env.ANDROID_HOME||process.env.ANDROID_SDK_ROOT||join(homedir(),'Library/Android/sdk');
 console.log('TATA_COMPILE '+JSON.stringify({work,artifact,signing,tools:platform==='android'?{adb:join(android,'platform-tools/adb'),apksigner:join(android,'build-tools',tools.buildTools,'apksigner')}:{},environment:{ANDROID_HOME:android,JAVA_HOME:join(shared,'java')}}));
 for await(const bytes of process.stdin)if(bytes.length)throw Error('安装消费通道只接受EOF');
}finally{if(!ci)rmSync(work,{recursive:true,force:true});}}
if(process.argv[1]&&import.meta.url===pathToFileURL(resolve(process.argv[1])).href){
 if(!['prepare','compile'].includes(command)||!(requested==='all'&&command==='compile'||['ios','android'].includes(requested))||command==='prepare'&&!ci)throw Error('用法：node scripts/build.mjs compile [all|android|ios]，Runner 使用 prepare android|ios');
 if(!ci)Object.assign(process.env,{PATH:join(shared,'bin')+':'+(process.env.PATH||'/usr/bin:/bin'),FLUTTER_ROOT:join(shared,'flutter'),CARGO_HOME:join(shared,'rust/cargo'),RUSTUP_HOME:join(shared,'rust/rustup'),ANDROID_HOME:join(shared,'android'),ANDROID_SDK_ROOT:join(shared,'android'),ANDROID_NDK_HOME:join(shared,'android/ndk',tools.ndk)});
 work=ci?resolve(process.env.PRODUCT_WORK??''):mkdtempSync(join(tmpdir(),'citizenwallet-installer-'));
 if(ci&&(!process.env.GITHUB_ENV||!work.startsWith(join(root,'build',requested)+sep)))throw Error('Runner 工程必须在对应平台的 build 目录内');
 await build();
}

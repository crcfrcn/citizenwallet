// 验证现行工作流的版本、附件和商店交付，所有外部命令均为本地模拟。 / Verify the version, attachment and store delivery of the current workflow, and all external commands are local simulations.

import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,readFileSync,writeFileSync,rmSync,existsSync,readdirSync,chmodSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {describeAction,platforms,repository} from '../scripts/config.mjs';
import {resolveCc58,bundleChains} from '../scripts/build.mjs';
const root=dirname(import.meta.dirname);

function workflowStep(platform,name){
 const workflow=readFileSync(join(root,'.github/workflows',platform+'.yml'),'utf8');
 const match=new RegExp(`^      - (?:name: ${name}|id: version\\n        name: ${name})\\n`, 'm').exec(workflow);
 assert.ok(match,`找不到 ${platform} 的 ${name}`);
 const body='        run: |\n',start=workflow.indexOf(body,match.index);assert.ok(start>match.index);
 return workflow.slice(start+body.length).match(/^(?: {10}[^\n]*\n)+/u)[0].replace(/^ {10}/gm,'');
}
function shell(script,env){execFileSync('/bin/bash',['-c',script],{cwd:root,env:{...process.env,...env},stdio:'pipe'});}

test('配置仅声明和引用，导入不派发、不生成现场',async()=>{
 const config=await import('../scripts/config.mjs');assert.equal(config.describeConfiguration().schema,1);
 const source=readFileSync(join(root,'scripts/config.mjs'),'utf8');assert.doesNotMatch(source,/\b(?:spawn|execFile|fetch|dispatch|readFile|writeFile)\s*\(/u);
 assert.equal(Object.hasOwn(config.describeConfiguration().configuration.items[0]||{},'value'),false);
});

test('各平台Workflow独立生成版本和清理，配置只声明数据',()=>{
 for(const target of Object.keys(platforms)){
  assert.deepEqual(describeAction({flow:'release',platform:target}),{repository,workflow:target+'.yml',ref:'main',inputs:{}});
  const source=readFileSync(join(root,'.github/workflows',target+'.yml'),'utf8');assert.match(source,/gh run delete/u);assert.match(source,/github\.run_number/u);
 }
});

// 本机安装已归控制台；产品公开流程不得恢复安装或下载入口。 / The installation of this machine has returned to the console; the product disclosure process shall not be restored to the installation or download entrance.
test('产品只声明自动化，拒绝旧的构建、测试和安装动作',()=>{
 assert.throws(()=>describeAction({flow:'test',platform:'android'}),/未声明/u);
 assert.throws(()=>describeAction({flow:'build',platform:'android'}),/未声明/u);
 assert.throws(()=>describeAction({flow:'install',platform:'ios'}),/未声明/u);
 const declaration=describeAction({flow:'release',platform:'android'});assert.equal(declaration.repository,repository);
});

// 执行真实工作流的附件回读片段；本仓假GitHub沿用官方文件名及默认分支行为，不访问网络。 / Execute the attachment backread fragment of the real workflow; this warehouse fake GitHub follows the official file name and default branch behavior, and does not access the network.
test('两平台准确SHA、ASCII附件及中文label生效，损坏附件和默认分支均失败并撤回候选',async t=>{
 const playFailures=['edit-http','upload-http','wrong-version','wrong-digest','invalid-receipt'];
 for(const target of ['ios','android'])for(const failure of (target==='android'?['','corrupt','default-target',...playFailures]:['','corrupt','default-target'])){
  const parent=join(root,'build/test');mkdirSync(parent,{recursive:true});const work=mkdtempSync(join(parent,'release-'));t.after(()=>rmSync(work,{recursive:true,force:true}));
  const version='1.2.3',title=`公民钱包·${platforms[target]}·v${version}`,base=`citizenwallet-${target}-v${version}`,output=join(work,'artifact');mkdirSync(output);
  for(const suffix of target==='ios'?['ipa']:['apk','aab'])writeFileSync(join(output,base+'.'+suffix),'synthetic '+suffix);
  writeFileSync(join(work,'chains.json'),JSON.stringify({repository:'crcfrcn/citizenchain',commit:'c'.repeat(40),chains_sha256:'d'.repeat(64),country_count:195,local_changes:false}));
  mkdirSync(join(work,'cc58'));writeFileSync(join(work,'cc58/release.json'),JSON.stringify({repository:'crcfrcn/cc58',tag:'v1.53.0',commit:'a'.repeat(40),crate_sha256:'b'.repeat(64)}));
  const settings={PRODUCT_WORK:work,PRODUCT_VERSION:version,PRODUCT_ARTIFACT:base,GITHUB_RUN_ID:'42',GITHUB_RUN_ATTEMPT:'1',GITHUB_RUN_NUMBER:'42',GITHUB_SHA:'a'.repeat(40)};
  shell(workflowStep(target,'装配并核对正式附件'),settings);
  const names=readdirSync(output).sort(),proof=JSON.parse(readFileSync(join(work,'proof.json')));
  assert.equal(names.length,target==='ios'?3:4);assert.ok(names.every(name=>/^[A-Za-z0-9._-]+$/u.test(name)));
  for(const asset of proof.assets){assert.equal(asset.label,title+'.'+asset.name.split('.').at(-1));assert.equal(asset.sha256,createHash('sha256').update(readFileSync(join(output,asset.name))).digest('hex'));}
  const source=join(work,'gh.mjs'),state=join(work,'state.json'),server=join(work,'server');mkdirSync(server);writeFileSync(state,JSON.stringify({tag:false,release:null}));
  writeFileSync(source,`
import {readFileSync,writeFileSync,copyFileSync,readdirSync,rmSync,statSync} from 'node:fs';
import {join,basename} from 'node:path';
const args=process.argv.slice(2),path=process.env.MOCK_STATE,server=process.env.MOCK_SERVER,state=JSON.parse(readFileSync(path));
const save=()=>writeFileSync(path,JSON.stringify(state)),emit=value=>process.stdout.write(JSON.stringify(value));
if(args[0]==='api'){
 const route=args.find(value=>value.startsWith('repos/'));
 if(args.includes('POST')){state.tag=true;save();emit({});}
 else if(args.includes('DELETE')){state.tag=false;save();emit({});}
 else if(route.includes('/releases/tags/'))emit(state.release);
 else if(route.includes('/git/ref/tags/'))emit({object:{type:'commit',sha:process.env.GITHUB_SHA}});
 else throw Error('不允许的合成API');
}else if(args[0]==='release'&&args[1]==='create'){
 const assets=[];
 for(const input of args.slice(3).filter(value=>value.includes('#'))){const [file,label]=input.split('#');const name=basename(file).replace(/[^A-Za-z0-9._-]/gu,'').replace(/^\\.+|\\.+$/gu,'');copyFileSync(file,join(server,name));assets.push({name,label,size:statSync(file).size});}
 state.release={name:args[2],tag_name:args[2],target_commitish:args.includes('--target')?args[args.indexOf('--target')+1]:'main',draft:true,prerelease:false,assets,body:readFileSync(args[args.indexOf('--notes-file')+1],'utf8')};save();
}else if(args[0]==='release'&&args[1]==='download'){
 const destination=args[args.indexOf('--dir')+1];for(const name of readdirSync(server))copyFileSync(join(server,name),join(destination,name));if(process.env.MOCK_CORRUPT==='1')writeFileSync(join(destination,readdirSync(server)[0]),'corrupt');
}else if(args[0]==='release'&&args[1]==='edit'){state.release.draft=false;save();}
else if(args[0]==='release'&&args[1]==='view'){if(!state.release)process.exit(1);emit({body:state.release.body});}
else if(args[0]==='release'&&args[1]==='delete'){state.release=null;state.tag=false;save();}
else throw Error('不允许的合成GitHub命令');
`);
  const executable=join(work,'gh');writeFileSync(executable,['#!/bin/sh','exec "$NODE_BINARY" "$MOCK_SOURCE" "$@"',''].join(String.fromCharCode(10)));chmodSync(executable,0o700);
  const playCalls=join(work,'play-calls.log');
  writeFileSync(join(work,'curl'),'#!'+process.execPath+'\n'+`
import assert from 'node:assert/strict';
import {appendFileSync,writeFileSync} from 'node:fs';
const args=process.argv.slice(2),url=new URL(args.at(-1)),stage=process.env.MOCK_PLAY;
assert.equal(url.origin,'https://androidpublisher.googleapis.com');
assert.ok(args.includes('Authorization: Bearer synthetic'));
assert.equal(args[args.indexOf('-w')+1],'%{http_code}');
const output=args[args.indexOf('-o')+1];
assert.ok(output.startsWith(process.env.PRODUCT_WORK+'/play-response-'));
const response=(code,body)=>{
 writeFileSync(output,typeof body==='string'?body:JSON.stringify(body));
 process.stdout.write(String(code));
};
const edits='/androidpublisher/v3/applications/com.crcfrcn.citizenwallet/edits';
if(url.pathname===edits){
 assert.equal(args[args.indexOf('--data')+1],'{}');
 appendFileSync(process.env.MOCK_PLAY_CALLS,'edit'+String.fromCharCode(10));
 if(stage==='edit-http')response(403,{error:'synthetic permission denied'});
 else response(200,{id:'1'});
}else if(url.pathname==='/upload'+edits+'/1/bundles'){
 assert.equal(url.search,'?uploadType=media');
 assert.equal(args[args.indexOf('--data-binary')+1],'@'+process.env.PRODUCT_WORK+'/artifact/'+process.env.PRODUCT_ARTIFACT+'.aab');
 appendFileSync(process.env.MOCK_PLAY_CALLS,'bundle'+String.fromCharCode(10));
 if(stage==='upload-http')response(409,{error:'synthetic duplicate version'});
 else if(stage==='invalid-receipt')response(200,'invalid JSON');
 else response(200,{versionCode:stage==='wrong-version'?41:42,sha256:stage==='wrong-digest'?'0'.repeat(64):process.env.MOCK_DIGEST});
}else throw Error('unexpected Play URL');
`,{mode:0o700});
  let script=workflowStep(target,'创建正式Tag和Release并逐件回读');
  if(failure==='default-target'){assert.ok(script.includes('--target "$GITHUB_SHA"'));script=script.replace('--target "$GITHUB_SHA"','');}
  const env={...settings,PLATFORM:target,GITHUB_REPOSITORY:repository,NODE_BINARY:process.execPath,MOCK_SOURCE:source,MOCK_STATE:state,MOCK_SERVER:server,MOCK_CORRUPT:failure==='corrupt'?'1':'0',PLAY_ACCESS_TOKEN:'synthetic',MOCK_PLAY:failure,MOCK_PLAY_CALLS:playCalls,MOCK_DIGEST:proof.assets.find(asset=>asset.name.endsWith('.aab'))?.sha256??'',PATH:work+':'+dirname(process.execPath)+':'+process.env.PATH};
  if(failure){assert.throws(()=>shell(script,env));const result=JSON.parse(readFileSync(state));assert.equal(result.release,null);assert.equal(result.tag,false);}
  else{shell(script,env);const result=JSON.parse(readFileSync(state));assert.equal(result.release.draft,false);assert.equal(result.release.target_commitish,settings.GITHUB_SHA);assert.deepEqual(result.release.assets.map(asset=>asset.name).sort(),names);for(const asset of result.release.assets)assert.equal(asset.label,title+'.'+asset.name.split('.').at(-1));}
  if(target==='android'&&(!failure||playFailures.includes(failure))){
   assert.equal(readFileSync(playCalls,'utf8'),failure==='edit-http'?'edit\n':'edit\nbundle\n');
  }else assert.equal(existsSync(playCalls),false);
 }
});

// 执行真实上传步骤，Apple工具仅用本仓合成命令模拟，不读取现有凭据或访问Apple。 / Perform the real upload steps. The Apple tool only simulates the synthetic command of this warehouse, and does not read the existing credentials or access Apple.
test('iOS验收成功后上传同一IPA，上传失败与缺少凭据均失败且私钥现场清理',async t=>{
 const workflow=readFileSync(join(root,'.github/workflows/ios.yml'),'utf8'),start=workflow.indexOf('      - name: 上传正式IPA到App Store Connect'),end=workflow.indexOf('\n      - ',start+1),block=workflow.slice(start,end),marker='        run: |\n';
 assert.ok(start>workflow.indexOf('      - name: 创建正式Tag和Release并逐件回读'));assert.ok(end>start);assert.doesNotMatch(block,/continue-on-error|if: always/u);
 const script=block.slice(block.indexOf(marker)+marker.length).split('\n').map(line=>line.startsWith('          ')?line.slice(10):line).join('\n');
 for(const failure of ['', 'upload','APPSTORE_KEYID','APPSTORE_ISSUERID','APPSTORE_PRIVATEKEY']){
  const parent=join(root,'build/test');mkdirSync(parent,{recursive:true});const work=mkdtempSync(join(parent,'appstore-'));t.after(()=>rmSync(work,{recursive:true,force:true}));
  const signing=join(work,'signing');mkdirSync(signing);mkdirSync(join(work,'artifact'));
  const ipa=join(work,'artifact','citizenwallet-ios-v1.2.3.ipa');writeFileSync(ipa,'synthetic IPA');
  const source=join(work,'upload.mjs'),argsFile=join(work,'args.json');
  const key='fixture';
  writeFileSync(source,`import {readFileSync,writeFileSync} from 'node:fs';import assert from 'node:assert/strict';import {join} from 'node:path';assert.equal(readFileSync(join(process.env.API_PRIVATE_KEYS_DIR,'AuthKey_'+process.env.APPSTORE_KEYID+'.p8'),'utf8'),process.env.APPSTORE_PRIVATEKEY+'\\n');writeFileSync(process.env.MOCK_ARGUMENTS,JSON.stringify(process.argv.slice(2)));process.exit(Number(process.env.MOCK_EXIT));`);
  const executable=join(work,'xcrun');writeFileSync(executable,'#!/bin/sh\nexec "$NODE_BINARY" "$MOCK_SOURCE" "$@"\n');chmodSync(executable,0o700);
  const env={PRODUCT_WORK:work,PRODUCT_VERSION:'1.2.3',PRODUCT_ARTIFACT:'citizenwallet-ios-v1.2.3',GITHUB_RUN_NUMBER:'42',APPSTORE_KEYID:'SYNTHETIC',
   APPSTORE_ISSUERID:'synthetic-issuer',APPSTORE_PRIVATEKEY:key,NODE_BINARY:process.execPath,
   MOCK_SOURCE:source,MOCK_ARGUMENTS:argsFile,MOCK_EXIT:failure==='upload'?'7':'0',
   PATH:work+':'+dirname(process.execPath)+':'+process.env.PATH};
  if(failure.startsWith('APPSTORE_'))env[failure]='';
  if(failure)assert.throws(()=>shell(script,env));else shell(script,env);
  assert.equal(existsSync(join(signing,'appstore')),false);
  if(failure.startsWith('APPSTORE_'))assert.equal(existsSync(argsFile),false);
  else assert.deepEqual(JSON.parse(readFileSync(argsFile)),['altool','--upload-package',ipa,'--api-key','SYNTHETIC','--api-issuer','synthetic-issuer','--output-format','json']);
  assert.equal(readFileSync(ipa,'utf8'),'synthetic IPA');
 }
});

test('钱包两平台不再声明独立发布动作或发布文件',()=>{
 for(const platform of ['ios','android'])assert.throws(()=>describeAction({flow:'publish',platform}),/未声明/u);
 assert.equal(existsSync(join(root,'scripts/publish.mjs')),false);
 // 商店凭据由本产品统一五字段声明，按同名共用控制台唯一值。 / Store credentials are declared by the unified five fields of this product, according to the unique value of the shared console of the same name.
 const config=readFileSync(join(root,'scripts/config.mjs'),'utf8');assert.match(config,/PLAY_SERVICEACCOUNT/u);assert.doesNotMatch(config,/\bPLAY_KEY\b/u);
 const workflow=readFileSync(join(root,'.github/workflows/android.yml'),'utf8');
 assert.match(workflow,/credentials_json: \$\{\{ secrets\.PLAY_SERVICEACCOUNT \}\}/u);assert.doesNotMatch(workflow,/secrets\.PLAY_KEY\b/u);
 assert.ok(workflow.indexOf('      - name: Google官方认证')<workflow.indexOf('      - name: 创建正式Tag和Release并逐件回读'));
 assert.match(workflow,/google-github-actions\/auth@[a-f0-9]{40}/u);assert.match(workflow,/create_credentials_file: false/u);
 assert.match(workflow,/access_token_scopes: https:\/\/www.googleapis.com\/auth\/androidpublisher/u);
 const delivery=workflowStep('android','创建正式Tag和Release并逐件回读');
 assert.match(delivery,/bundles\?uploadType=media/u);
 assert.match(delivery,/\.versionCode\|tostring/u);
 assert.match(delivery,/\.sha256\|ascii_downcase/u);
 assert.doesNotMatch(delivery,/tracks\/production|:commit|changesNotSentForReview/u);
});

test('两端从正式Release及全部Tag递增，发布后失败、残留Tag和并发冲突均不重用版本',t=>{
 const parent=join(root,'build/test');mkdirSync(parent,{recursive:true});const work=mkdtempSync(join(parent,'version-'));t.after(()=>rmSync(work,{recursive:true,force:true}));
 writeFileSync(join(work,'gh'),'#!'+process.execPath+'\n'+`
const fs=require('node:fs'),route=process.argv.find(v=>v.startsWith('repos/')),prefix='公民钱包·'+process.env.MOCK_TITLE+'·v',mode=process.env.MOCK_MODE;
if(mode==='api-failure')process.exit(1);
let counter=Number(fs.existsSync(process.env.COUNTER)?fs.readFileSync(process.env.COUNTER,'utf8'):0)+1;fs.writeFileSync(process.env.COUNTER,String(counter));
if(route.endsWith('/releases?per_page=100'))console.log(JSON.stringify([[...(mode==='empty'?[]:[{draft:false,prerelease:false,tag_name:prefix+'1.0.6'}]),{draft:true,prerelease:false,tag_name:prefix+'9.0.0'},{draft:false,prerelease:true,tag_name:prefix+'8.0.0'},{draft:false,prerelease:false,tag_name:'other·v99.0.0'}]]));
else if(route.endsWith('/git/matching-refs/tags/')){let versions=mode==='empty'?[]:mode==='big'?['1.0.9007199254740993']:mode==='orphan'?['1.0.8']:['1.0.6'];if(mode==='conflict'&&counter>=4)versions.push('1.0.7');console.log(JSON.stringify([versions.map(v=>({ref:'refs/tags/'+prefix+v}))]));}
else process.exit(1);
`,{mode:0o700});
 const initial=/^version:\s*([^+\s]+)/mu.exec(readFileSync(join(root,'pubspec.yaml'),'utf8'))[1];
 for(const platform of Object.keys(platforms))for(const [mode,expected]of [['empty',initial],['published','1.0.7'],['orphan','1.0.9'],['big','1.0.9007199254740994'],['conflict',null],['api-failure',null]]){
  const output=join(work,platform+'.env'),counter=join(work,'counter');writeFileSync(output,'');writeFileSync(counter,'0');
  const env={PATH:work+':'+dirname(process.execPath)+':/usr/bin:/bin',GITHUB_REPOSITORY:repository,GITHUB_OUTPUT:output,RUNNER_TEMP:work,MOCK_TITLE:platforms[platform],MOCK_MODE:mode,COUNTER:counter};
  if(expected===null){assert.throws(()=>shell(workflowStep(platform,'计算本Run版本'),env));assert.equal(readFileSync(output,'utf8'),'');}
  else{shell(workflowStep(platform,'计算本Run版本'),env);assert.equal(readFileSync(output,'utf8').trim(),'version='+expected);}
 }
});

test('设置页只显示设备已安装版本，版本初值只有pubspec一处',()=>{
 const page=readFileSync(join(root,'lib/pages/settings.dart'),'utf8');
 assert.match(page,/PackageInfo\.fromPlatform\(\)/u);assert.match(page,/CitizenWalletApp\.text\(["']unknownVersion["']\)/u);
 assert.doesNotMatch(page,/api\.github\.com|itunes\.apple\.com|checkUpdate|downloadUpdate/u);
 assert.doesNotMatch(readFileSync(join(root,'scripts/config.mjs'),'utf8'),/initialVersion/u);
 for(const platform of Object.keys(platforms)){
  const workflow=readFileSync(join(root,'.github/workflows',platform+'.yml'),'utf8');
  assert.doesNotMatch(workflowStep(platform,'计算本Run版本'),/status=success|artifacts/u);assert.match(workflow,/highest\[2\]\+1n/u);
  assert.doesNotMatch(workflow,/previous\.json|artifact\.name\.slice/u);
 }
});


test('CC58 仅解析正式Rust发布，不读取网络登记表；拒绝预发布及损坏附件',async()=>{
 const commit='a'.repeat(40),crate=Buffer.from('synthetic Rust crate');
 const read=file=>String(file).endsWith('Cargo.lock') ? `[[package]]\nname = "cc58"\nversion = "1.99.0"\nsource = "git+https://github.com/crcfrcn/cc58.git?rev=${commit}#${commit}"\n` : `cc58 = { git = "https://github.com/crcfrcn/cc58.git", rev = "${commit}" }`;
 const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
 const manifest=Buffer.from(JSON.stringify({repository:'crcfrcn/cc58',tag:'v1.99.0',version:'1.99.0',source_sha:commit,
  verification:{run_id:42,head_sha:commit,conclusion:'success'},assets:[{name:'cc58-1.99.0.crate',sha256:hash(crate)}]}));
 for(const broken of ['', 'prerelease','tag','run','asset']){
  const calls=[];
  const fetchImpl=async url=>{
   calls.push(url);
   if(url.endsWith('/releases/tags/v1.99.0'))return Response.json({tag_name:'v1.99.0',draft:false,prerelease:broken==='prerelease',assets:[
    {name:'release-manifest.json',url:'https://api.github.com/manifest',digest:'sha256:'+hash(manifest)},
    {name:'cc58-1.99.0.crate',url:'https://api.github.com/crate',digest:'sha256:'+hash(crate)}]});
   if(url.includes('/git/ref/tags/'))return Response.json({object:{type:'commit',sha:broken==='tag'?'c'.repeat(40):commit}});
   if(url.endsWith('/manifest'))return new Response(manifest);
   if(url.endsWith('/crate'))return new Response(broken==='asset'?Buffer.from('corrupt'):crate);
   if(url.includes('/actions/runs/'))return Response.json({head_sha:commit,status:'completed',conclusion:broken==='run'?'failure':'success'});
   throw Error('Unexpected API '+url);
  };
  if(broken)await assert.rejects(resolveCc58({fetchImpl,read}));
  else{const resolved=await resolveCc58({fetchImpl,read});assert.equal(resolved.commit,commit);assert.equal(resolved.tag,'v1.99.0');assert.equal(resolved.crate_sha256,hash(crate));assert.equal(calls.filter(url=>url.endsWith('/releases/tags/v1.99.0')).length,1);}
 }
 await assert.rejects(resolveCc58({read:()=>'',fetchImpl:()=>assert.fail('锁缺失时不得请求网络')}),/声明与锁不一致/);
});


test('钱包原样交付公民链唯一完整链规且不维护源副本',()=>{
 const source=join(root,'../citizenchain/chains');
 const original=readFileSync(join(root,'pubspec.yaml'),'utf8');
 assert.match(original,/    - assets\/chains\//u);
 assert.equal(existsSync(join(root,'chains')),false);
 const parent=join(root,'build/test');mkdirSync(parent,{recursive:true});
 const project=mkdtempSync(join(parent,'chain-assets-'));
 try{
  writeFileSync(join(project,'pubspec.yaml'),original);
  bundleChains(project,source);
  const files=readdirSync(source).filter(file=>file.endsWith('.json')).sort();
  assert.equal(files.length,195);
  assert.deepEqual(readdirSync(join(project,'assets/chains')).sort(),files);
  for(const file of files)assert.deepEqual(readFileSync(join(project,'assets/chains',file)),readFileSync(join(source,file)));
  assert.match(readFileSync(join(project,'pubspec.yaml'),'utf8'),/    - assets\/chains\//u);
  assert.equal(existsSync(join(project,'chains')),false);
  assert.equal(existsSync(join(project,'lib/wallet/country.dart')),false);
  assert.equal(readFileSync(join(root,'pubspec.yaml'),'utf8'),original);
 }finally{rmSync(project,{recursive:true,force:true});}
});

// 执行真实收尾片段，核对发布后失败仍清理正式版，Run保留数量和分组不变。
test('两端仅保留一个正式Release和Tag，Run成功失败各一条且不删除活动任务',t=>{
 const parent=join(root,'build/test');mkdirSync(parent,{recursive:true});const work=mkdtempSync(join(parent,'retention-'));t.after(()=>rmSync(work,{recursive:true,force:true}));
 writeFileSync(join(work,'gh'),'#!'+process.execPath+'\n'+`
const fs=require('node:fs'),args=process.argv.slice(2),route=args.find(x=>x.startsWith('repos/')),prefix=process.env.PREFIX,log=process.env.LOG;
if(args[0]==='release'&&args[1]==='delete'){fs.appendFileSync(log,'release '+args[2]+'\\n');}
else if(args[0]==='run'&&args[1]==='delete'){fs.appendFileSync(log,'run '+args[2]+'\\n');}
else if(args.includes('DELETE')){fs.appendFileSync(log,'tag '+decodeURIComponent(route.split('/tags/')[1])+'\\n');}
else if(route.includes('/actions/caches'))console.log(JSON.stringify([{actions_caches:[]}]));
else if(route.includes('/releases?'))console.log(JSON.stringify([[{id:1,tag_name:prefix+'1.0.5',draft:false,prerelease:false,published_at:'2026-01-01'},{id:2,tag_name:prefix+'1.0.6',draft:false,prerelease:false,published_at:'2026-02-01'}]]));
else if(route.includes('/git/matching-refs/'))console.log(JSON.stringify([[{ref:'refs/tags/'+prefix+'1.0.6'},{ref:'refs/tags/'+prefix+'1.0.7'},{ref:'refs/tags/other·v9.0.0'}]]));
else if(route.includes('/actions/workflows/'))console.log(JSON.stringify([{workflow_runs:[{id:42,run_number:42,status:'in_progress'},{id:7,run_number:7,status:'completed',conclusion:'success'},{id:6,run_number:6,status:'completed',conclusion:'failure'},{id:5,run_number:5,status:'completed',conclusion:'failure'},{id:99,run_number:99,status:'in_progress'}]}]));
else process.exit(1);
`,{mode:0o700});
 for(const platform of Object.keys(platforms))for(const result of ['success','failure']){
  const log=join(work,'actions');writeFileSync(log,'');const prefix='公民钱包·'+platforms[platform]+'·v';
  shell(workflowStep(platform,'保留本平台最新版本、成功失败记录和缓存'),{PATH:work+':'+process.env.PATH,RUNNER_TEMP:work,GITHUB_REPOSITORY:repository,GITHUB_WORKFLOW_REF:repository+'/.github/workflows/'+platform+'.yml@refs/heads/main',GITHUB_RUN_ID:'42',RESULT:result,PREFIX:prefix,CACHE_PREFIX:'citizenwallet-'+platform+'-',LOG:log});
  const deleted=readFileSync(log,'utf8').trim().split('\n');
  assert.ok(deleted.includes('release '+prefix+'1.0.5'));assert.ok(deleted.includes('tag '+prefix+'1.0.7'));
  assert.ok(!deleted.some(v=>v.includes(prefix+'1.0.6')||v.includes('other·')||v==='run 99'||v==='run 42'));
  assert.deepEqual(deleted.filter(v=>v.startsWith('run ')).sort(),(result==='success'?['run 5','run 7']:['run 5','run 6']).sort());
 }
});

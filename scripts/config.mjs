// 声明钱包构建配置、工具和共享认证源码需求及控制台动作。 / Declare the requirements of wallet building configuration, tools and sharing authentication source code and console actions.

// 本产品配置需求的公开入口；只登记名称、类型和规则，不保存配置值。 / Public entry point for product configuration requirements; register only names, types, and rules without storing values.
export const manifest=Object.freeze({
  "schema": 1,
  "product_id": "citizenwallet",
  "configuration": {
    "id": "citizenwallet",
    "kind": "mobile",
    "title": "公民钱包配置",
    "items": [
      {
        "name": "APP_KEY",
        "description": "安卓应用正式签名材料",
        "accessLevel": "protected",
        "kind": "android-signing",
        "format": "不适用"
      },
      {
        "name": "IOS_KEY",
        "description": "苹果移动应用正式签名证书",
        "accessLevel": "protected",
        "kind": "ios-signing",
        "format": "不适用"
      },
      {
        "name": "CITIZENWALLET_PROFILE",
        "description": "公民钱包描述文件",
        "accessLevel": "protected",
        "kind": "ios-signing",
        "format": "ios_profile:ios.citizenwallet"
      },
      {
        "name": "APPSTORE_PRIVATEKEY",
        "description": "苹果商店接口私钥",
        "accessLevel": "protected",
        "kind": "不适用",
        "format": "不适用"
      },
      {
        "name": "APPSTORE_KEYID",
        "description": "苹果商店接口密钥编号",
        "accessLevel": "protected",
        "kind": "不适用",
        "format": "不适用"
      },
      {
        "name": "APPSTORE_ISSUERID",
        "description": "苹果商店接口签发者编号",
        "accessLevel": "protected",
        "kind": "不适用",
        "format": "不适用"
      },
      {
        "name": "PLAY_SERVICEACCOUNT",
        "description": "谷歌商店服务账号凭据",
        "accessLevel": "protected",
        "kind": "不适用",
        "format": "不适用"
      }
    ]
  }
});
export function describeConfiguration(){return JSON.parse(JSON.stringify(manifest));}

// 只有产品、工具和入口声明；所有执行函数归build.mjs。 / Only products, tools and entrance declarations; all execution functions belong to build.mjs.
export const repository="crcfrcn/citizenwallet";
// 共享交易认证核心的源码仓库；构建时优先复用本机公民链源码。 / Share the source code repository of the transaction authentication core; reuse the native CitizenChain source code when building.
export const chainRepository='crcfrcn/citizenchain';
export const cc58Repository='crcfrcn/cc58';
export const sdkRepository='crcfrcn/citizensdk';
export const tools=Object.freeze({"node": "25.2.1", "rust": "1.97.1", "flutter": "3.47.2", "buildTools": "36.0.0", "ndk": "28.2.13676358", "gradle": "9.1.0", "agp": "9.0.1", "kotlin": "2.2.20", "cocoapods": "1.17.0"});
export const platforms=Object.freeze({"ios": "iOS", "android": "Android"});

// 本产品Workflow坐标声明。 / Workflow-coordinate declarations for this product.
export const workflows=Object.freeze({"ios":"ios.yml","android":"android.yml"});

// 只返回声明数据；派发与观察归通用调用方，版本及交付归本仓YAML。 / Return declaration data only; the shared caller owns dispatch/observation, and this repository's YAML owns versions and delivery.
export function describeAction({flow,platform,inputs={}}){
 const workflow=workflows[platform];
 if(flow==='release'&&workflow)return {repository:"crcfrcn/citizenwallet",workflow,ref:'main',inputs};
 throw Error('本产品未声明该流程：'+flow+'·'+platform);
}

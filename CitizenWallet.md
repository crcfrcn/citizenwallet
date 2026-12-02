# 公民钱包

公民钱包是面向iOS和Android的离线账户与扫码签名产品。它帮助用户创建、恢复和管理签名账户，在独立设备上审阅来自公民App、节点或其他受支持产品的请求，再由用户亲自确认签名。

## 钱包与账户管理

- 创建钱包，选择支持的助记词数量并完成备份确认。
- 使用原助记词及需要的恢复信息导入钱包。
- 在同一钱包中管理多个经典或抗量子签名账户。
- 修改钱包和账户名称，名称最多10个字。
- 查看账户信息、显示账户二维码及管理本机钱包。
- 在设备授权和敏感内容保护条件满足时查看备份资料。

## 扫码审阅与签名

用户扫描签名请求后，钱包展示能够识别的实际事项，例如收款账户、金额、机构、公民号或治理对象。用户应核对钱包屏幕中的内容，再自行决定确认或取消。

正常请求显示可确认状态；无法识别、字段冲突、账户不符、创世哈希或签名尾不合法、交易版本不受支持、过期等请求会被拒绝签名。

确认后，钱包出示签名响应二维码，由发起操作的应用扫描并继续办理。公民钱包完成签名，不把签名完成当作该交易已在链上执行成功。

## 支持的业务场景

- 登录及账户授权。
- 公民身份确认、首次绑定及绑定账户更换等支持的身份事项。
- 普通转账、个人多签及相应机构资金操作。
- 已登记的提案、投票、立法、协议升级和验证密钥等治理事项。
- 本机岗位访问、清算解密及其他已登记的业务授权。
- 充值信息确认及受支持产品的发布、部署授权。

每种业务按自己的请求内容接受审阅，钱包不会因为同样使用二维码就把不同操作当作同一授权。

## 跨链转账与同钱包兑换 / Cross-chain transfers and same-wallet swaps

- 支持已登记的跨链转出28.2、本链外来资产转账28.6，以及固定支付29.3、固定到账29.4两种直接兑换；兑换接收账户必须与签名账户一致，同账户跨链转账可以签名。未登记动作、解析异常、账户不符及不受支持的交易版本红色拒签；完整解析且账户匹配的已登记动作绿色可签。<br>Registered cross-chain sends (28.2), local foreign-asset transfers (28.6), and direct exact-input (29.3) or exact-output (29.4) swaps are supported. Swap proceeds must return to the signer; transfers to the same account on another chain are allowed. Unregistered actions, malformed payloads, account mismatches and unsupported transaction versions are rejected in red. Registered, fully parsed requests with matching accounts are signable in green.
- 执行链、接收链及发行链以待签内容中的创世哈希区分，名称、国家码、币名及精度只引用公民链唯一完整链规的随包原样副本。资料不足时展示创世哈希、资产编号和原始最小单位；29号本链外来资产编号不能凭空当作某国货币。<br>Execution, destination and issuer chains are distinguished by signed genesis hashes. Names, country codes, symbols and precision come only from verbatim bundled copies of the canonical CitizenChain specifications. Missing data is shown as hashes, asset IDs and raw smallest units. A local index-29 foreign-asset ID does not establish its issuing country or currency.
- 钱包显示签入的金额、接收账户、跨链有效期及兑换最少到账／最大支付，不计算未经核验的滑点百分比。转账按发送链规则收其本币；项目兑换规则仅收0.1% LP费、不另收转账费。这些费用规则作为说明展示，实际扣费金额和执行费率不能由本次离线请求独立核实。<br>The wallet displays signed amounts, recipients, cross-chain expiry and minimum output/maximum input, without inventing a slippage percentage. Transfers use sending-chain rules and native fees; project swaps charge only a 0.1% LP fee without an extra transfer fee. These are policy notices; actual charges and execution rates cannot be independently verified from the offline request.
- 绿色不代表余额、资金池、价格、链上登记、最终性或到账已经验证。钱包只离线审阅和签名，联网节点负责提交及查询结果；继续复用原二维码和签名协议，不携带新证明或检查点。<br>Green does not verify balances, pools, prices, on-chain registration, finality or delivery. The wallet only reviews and signs offline; the online node submits and checks results. Existing QR and signature protocols are reused without new proofs or checkpoints.

## 离线使用方式

1. 在钱包设备准备和核对自己的账户。
2. 让联网产品生成需要确认的二维码。
3. 使用公民钱包扫描并审阅完整事项。
4. 在设备上亲自确认签名。
5. 将响应二维码交回联网产品，继续查看提交和执行结果。

钱包自身以离线账户和签名为职责，联网应用负责发起业务、广播交易和读取链上结果。重要备份由用户自行保管，应用不应把私钥或助记词发送给聊天、网页或普通网络服务。

本文介绍钱包功能和操作方式；账户派生、硬件保护、二维码编码、签名域及交付实现另见技术文档。

## 技术文档

- [钱包与发币](../tataconsole/work/Citizen/钱包与发币.md)

[许可证](LICENSE)

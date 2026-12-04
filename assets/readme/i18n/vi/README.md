<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Ngôn ngữ"> <strong>Tiếng Việt</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português</a><br>
<a href="../ru/README.md" lang="ru" hreflang="ru">Русский</a><br>
<a href="../ar/README.md" lang="ar" hreflang="ar">العربية</a><br>
<a href="../hi/README.md" lang="hi" hreflang="hi">हिन्दी</a><br>
<a href="../ja/README.md" lang="ja" hreflang="ja">日本語</a><br>
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt ✓</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="Logo CitizenWallet"></p>

# Ví công dân · CitizenWallet

**Đó là ví của riêng bạn và bạn tự đưa ra quyết định. Đọc rõ ràng những gì bạn muốn ký trước, sau đó trực tiếp xác nhận.**

CitizenWallet là sản phẩm quản lý tài khoản offline và chữ ký mã QR dành cho iOS và Android. Nó lưu tài khoản trên các thiết bị độc lập, xem xét các yêu cầu từ CitizenApp, các nút hoặc các sản phẩm được hỗ trợ khác và trả về kết quả đã ký bằng cách phản hồi mã QR.

[Bắt đầu](#start) · [Quét mã QR để ký](#signing) · [Xem lại ranh giới](#review) · [Phát triển và xây dựng](#build) · Điều hướng mã nguồn [Điều hướng mã nguồn](#source)

![Minh họa trải nghiệm sản phẩm cho quản lý, đánh giá và xác nhận ví ngoại tuyến](../../../../icons/story.gif)

## Phân công lao động sản phẩm

Yêu cầu tạo sản phẩm được kết nối ![Sản phẩm kết nối mạng tạo ra yêu cầu, ngoại tuyến CitizenWallet xem xét chữ ký, và các sản phẩm kết nối tiếp tục gửi và truy vấn](overview.svg)

| Sản phẩm | Những điều có trách nhiệm |
|---|---|
| CitizenApp, nút hoặc bàn làm việc | Bắt đầu kinh doanh, chuẩn bị các yêu cầu có thể xem xét, truyền tải các giao dịch và đọc kết quả trên chuỗi |
| CitizenWallet | Tạo và khôi phục tài khoản, xem xét ngoại tuyến, ủy quyền chữ ký, xuất trình mã phản hồi |
| Thời gian chạy CitizenChain | Xác minh chữ ký, trình độ kinh doanh và quy tắc trên chuỗi để xác định kết quả thực hiện thực tế |

Thiết bị ví không cần phải kết nối với Internet. Ủy quyền chữ ký dành cho các yêu cầu cụ thể và việc hoàn thành chữ ký và hiệu quả giao dịch cuối cùng được xác nhận riêng.

<a id="start"></a>

## Bắt đầu

### Nhận phần mềm

Kiểm tra dữ liệu phân phối và xác minh của nền tảng tương ứng trên trang phát hành chính thức [Trang phát hành chính thức](https://github.com/crcfrcn/citizenwallet/releases) hoặc sử dụng các kênh cửa hàng đã được mở trên trang web chính thức. APK của Android được sử dụng để cài đặt, AAB được sử dụng để phân phối tại cửa hàng; iOS được cài đặt thông qua cửa hàng hiện hành hoặc kênh thử nghiệm được ủy quyền và IPA yêu cầu phải có đủ điều kiện ký và phân phối phù hợp.

### Chuẩn bị tài khoản của riêng bạn

1. Tạo ví mới hoặc nhập ví đó bằng cụm từ ghi nhớ của riêng bạn và thông tin khôi phục cần thiết.
2. Làm theo lời nhắc để hoàn tất xác nhận sao lưu và giữ lại cụm từ ghi nhớ cũng như dữ liệu khôi phục tương ứng.
3. Quản lý tài khoản phái sinh trong cùng một ví, xem loại tài khoản và địa chỉ; tên ví và tên tài khoản có thể dài tối đa 10 ký tự.
4. Xuất trình mã QR tài khoản hoặc địa chỉ công khai cho sản phẩm được kết nối. Khóa riêng và cụm từ ghi nhớ vẫn còn trên thiết bị ký và bản sao lưu của riêng bạn.

Các phương pháp chữ ký khác nhau lấy tài khoản theo quy tắc riêng của chúng; các quy tắc giai đoạn được sử dụng trong các giao dịch gốc được xác định bởi chuỗi mục tiêu. Các bản cập nhật phần mềm hoặc thay đổi giai đoạn sẽ không tự động chuyển đổi tài khoản hoặc di chuyển số dư.

<a id="signing"></a>

## Hoàn tất quá trình quét và ký

![Quá trình chuẩn bị tài khoản, bảo mật sao lưu, quét yêu cầu, xem xét mục và trình bày mã phản hồi](workflow.svg)

1. Chọn tài khoản doanh nghiệp và chữ ký trong sản phẩm trực tuyến và tạo mã yêu cầu chữ ký.
2. Sử dụng CitizenWallet để quét yêu cầu kiểm tra tài khoản hiện tại và ý nghĩa thực tế của hoạt động kinh doanh.
3. Kiểm tra các trường có liên quan như người nhận thanh toán, số tiền, nhận dạng chuỗi, tổ chức, CID hoặc đối tượng quản trị.
4. Xác nhận chữ ký thông qua ủy quyền thiết bị và xuất trình mã QR phản hồi chữ ký; những yêu cầu không được chấp thuận có thể bị hủy bỏ.
5. Sản phẩm được nối mạng sẽ quét lại mã phản hồi và tiếp tục gửi, đồng thời kết quả thực thi cuối cùng được xem trên sản phẩm gốc.

Các yêu cầu như đã hết hạn, không thể nhận dạng, xung đột phân tích cú pháp, tài khoản không nhất quán, hàm băm hoặc đuôi chữ ký tạo không hợp lệ và các phiên bản giao dịch không được hỗ trợ sẽ bị từ chối. Dữ liệu nhạy cảm sẽ chỉ được hiển thị khi đáp ứng các điều kiện bảo vệ thiết bị; ảnh chụp màn hình, bản ghi màn hình hoặc lỗi bảo vệ sẽ ảnh hưởng đến quá trình hiển thị và ủy quyền tương ứng.

<a id="review"></a>

## Những doanh nghiệp nào có thể được xem xét?

| Danh mục | Đã kết nối với hiện trường |
|---|---|
| Danh tính và ủy quyền | Đăng nhập, xác nhận quyền công dân, ràng buộc đầu tiên, thay đổi ràng buộc được hỗ trợ và tiếp cận công việc |
| Hoạt động quỹ | Chuyển khoản thông thường, đa chữ ký cá nhân, quỹ tổ chức, chuyển khoản xuyên chuỗi và chuyển tài sản bên ngoài trong chuỗi này |
| Trao đổi bằng ví | Đối với chuyển đổi trực tiếp thanh toán cố định hoặc tiền gửi cố định, tài khoản nhận tiền phải là tài khoản chữ ký giống nhau |
| quản trị công | Đề xuất đã đăng ký, phiếu bầu, luật pháp, nâng cấp và khóa xác minh, v.v. |
| Ủy quyền khác | Giải mã thanh lý, xác nhận thông tin nạp tiền và ủy quyền triển khai và phát hành đã đăng ký |

Chuyển giao chuỗi chéo di chuyển các tài sản được phát hành ban đầu và người được trả tiền có thể khác nhau; trao đổi trong cùng một ví trao đổi một loại tiền tệ do một người nắm giữ lấy một loại tiền khác và đầu ra được trả về cùng một tài khoản chữ ký. Ví xem xét nội dung đã được kiểm tra trong yêu cầu và không tạo tác vụ chuỗi chéo cho các sản phẩm được nối mạng.

**có tín hiệu màu xanh lá cây cho biết rằng yêu cầu đăng ký đã được phân tích cú pháp đầy đủ và tài khoản cũng như xác minh ngoại tuyến khác đã được thông qua. Số dư**, quỹ quỹ, giá thị trường, tỷ giá thực tế, đăng ký trên chuỗi, tính hữu hạn và thời gian đến vẫn cần được phía mạng xác minh. Khi dữ liệu không đủ, hàm băm tạo, số tài sản và đơn vị gốc sẽ được hiển thị, đồng thời loại tiền tệ và độ chính xác sẽ không được suy ra dựa trên số đó.

<a id="build"></a>

## Phát triển, xây dựng và cung cấp

Giao diện sử dụng Flutter/Dart và lõi chữ ký được cung cấp bởi quá trình triển khai Rust và kết nối giao thức chung của kho `signing/` này. Nó được duy trì và xuất bản độc lập với Ứng dụng Internet.

Việc xây dựng mã nguồn yêu cầu `citizenchain/` cùng cấp, được sử dụng để chia sẻ ngôn ngữ, giao thức mã QR, xác thực chữ ký và các quy tắc chuỗi hoàn chỉnh duy nhất. Để biết các phiên bản và phần phụ thuộc, hãy xem tuyên bố cốt lõi chữ ký [pubspec.yaml](../../../../pubspec.yaml), [Ký vào câu lệnh cốt lõi](../../../../signing/Cargo.toml) và tuyên bố công cụ [Khai báo công cụ](../../../../scripts/config.mjs).

Các công cụ khai báo hiện tại bao gồm Node.js `25.2.1`, Rust `1.97.1` và Flutter `3.47.2`; các bản dựng gốc dành cho thiết bị di động cũng yêu cầu SDK/NDK, Xcode và CocoaPods tương ứng của Android. Phiên bản cụ thể và các bước phân phối chính thức tuân theo quy trình làm việc [Quy trình làm việc](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Chọn một nền tảng tại một thời điểm. Mục gốc hiện tại đọc thư mục công cụ gốc đã được khai báo, xác minh phiên bản chính thức CC58 đã cố định, tập hợp đặc tả chuỗi hoàn chỉnh và thư viện chữ ký Rust, đồng thời xây dựng nó trong một dự án độc lập. Nó xuất ra `TATA_COMPILE` để ký, cài đặt và sản xuất, đồng thời dọn sạch vòng hiện tại của địa điểm tạm thời sau khi hoàn thành; người gọi cần hoàn thành việc sản xuất sản phẩm trước khi trang web được phát hành. Quá trình biên dịch gốc iOS sử dụng các ứng dụng chưa được ký và bản phân phối chính thức sử dụng quy trình công việc hiện có.

Khi xây dựng sản phẩm, bạn nên kiểm tra xem lõi chữ ký, quy tắc chuỗi, giao thức mã QR và giao diện ví có được phân phối theo cách tương tự hay không. Việc xem xét và hoàn trả ngoại tuyến cũng như việc chấp nhận thiết bị của chuỗi cách ly thiết bị đầu cuối-ví-ví mạng hoàn chỉnh được tiến hành riêng biệt.

<a id="source"></a>

## Điều hướng mã nguồn

| con đường | Trách nhiệm |
|---|---|
| [`lib/`](../../../../lib/) | Trang, tương tác tài khoản, đánh giá quét mã QR, bảo vệ thiết bị và tổ chức quy trình |
| [`signing/`](../../../../signing/) | Sản phẩm này Rust signature và lõi phái sinh tài khoản |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Khả năng đầu vào và thiết bị của nền tảng di động |
| [`test/`](../../../../test/) | Ví, đánh giá, bảo vệ thiết bị và hoàn trả hợp đồng xây dựng |
| [`scripts/`](../../../../scripts/) | Khai báo công cụ, kiểm tra phụ thuộc cố định và lắp ráp kỹ thuật độc lập |
| [`icons/`](../../../../icons/) | Biểu tượng ví này và hướng dẫn trải nghiệm sản phẩm |

## Tài liệu và giấy phép

[Tính năng chi tiết và hướng dẫn đánh giá](../../../../CitizenWallet.md) · [Mạng CitizenApp](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Mã riêng độc lập sử dụng [MIT](../../../../LICENSE), đồng thời mã và phần phụ thuộc của bên thứ ba giữ lại giấy phép tương ứng của chúng.

---

Bản dịch này là bản dịch máy; các lệnh, đường dẫn và tên giao diện vẫn giữ nguyên và ý nghĩa kỹ thuật tuân theo văn bản gốc tiếng Trung giản thể. [简体中文](../../../../README.md)

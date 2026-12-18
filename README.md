# SURVIVAL BATTLE ROYALE VIP

Game sinh tồn 3D offline dành cho iPhone chạy iOS 15.0 trở lên. Dự án dùng SwiftUI cho menu và HUD, SceneKit cho cảnh 3D, AVFoundation cho âm thanh và mô phỏng Swift độc lập với bộ dựng hình. Trang phục, bản đồ, nhận diện, âm thanh và key art được tạo cho dự án này. Khuôn mặt được tạo hình từ lưới MakeHuman phát hành theo CC0.

## Chơi

| Chế độ | Luật chơi |
| --- | --- |
| Solo Battle Royale | Nhảy dù, thu thập trang bị và sống sót trước 15 bot. |
| Duo | Ghép với một đồng đội AI. Đội còn người sống cuối cùng thắng. |
| Squad | Ghép với ba đồng đội AI. Đội còn người sống cuối cùng thắng. |
| Team Deathmatch | 4 đấu 4, có hồi sinh. Trận kết thúc khi chạm 20 điểm hoặc hết 5 phút. |
| Training Mode | Thử trang bị và kết thúc bài tập sau khi hạ 12 mục tiêu di động. |

Tại sảnh, chọn nhân vật Atlas, Ember hoặc Ion. Vuốt mô hình 3D trong màn chọn nhân vật để xem từ các góc khác nhau. Chọn bản đồ **Frostline** hoặc **Glass Basin**, và một trong ba cấp độ AI. Bot tìm trang bị, giao chiến với nhau, tìm vật cản khi yếu máu và chạy vào vòng bo. Vòng bo thu hẹp theo giai đoạn và gây sát thương ngoài vùng an toàn.

- Dùng joystick trái để di chuyển. Vuốt sân trống để xoay camera. Có thể di chuyển, xoay và bắn cùng lúc bằng nhiều ngón.
- Bấm **Lao xuống** khi đang treo dù. Trên mặt đất, dùng **Ngồi**, **Nằm** hoặc **Nhảy**. Bấm lại nút tư thế để đứng. Nhân vật khuỵu gối khi ngồi, chống tay khi xuống nằm, co gối giữa cú nhảy và chùng chân khi tiếp đất.
- Giữ nút bắn và kéo chính ngón đó xuống để ghìm tâm. Kéo ngang để xoay hướng trong lúc bắn. Bạn có thể đồng thời dùng joystick bằng ngón khác. Bấm **Ngắm** để nhìn qua kính của súng đang cầm, bấm lại để thoát. Nút **TPS/FPS** đổi góc nhìn khi ngoài ống ngắm.
- Bấm tên món đồ khi ở gần để nhặt. Đổi giữa gậy cận chiến và tối đa hai món trang bị. Bấm **Nạp đạn** để nạp băng đạn hoặc quả cầu Nova kế tiếp.
- Bấm **Hồi** khi có túi hồi phục. Thanh trắng là máu, thanh xanh là giáp. Bản đồ mini hiển thị hướng người chơi, đồng đội và vòng bo.
- Game tự tạm dừng và lưu khi iOS đưa ứng dụng ra nền. **Lưu và về trang chính** cho phép thoát giữa trận. **Tiếp tục trận** khôi phục vị trí, bot, trang bị và vòng bo. Game cũng lưu mỗi 5 giây và giữ lịch sử 30 trận trên thiết bị.

Kho đồ hiển thị bảy loại trang bị và thông số trong game. AR, sniper, SMG, shotgun, pistol, Nova Orb và Arc Baton có thông số, mô hình, chuyển động và âm thanh riêng. Mặc định game chạy ở mục tiêu 30 FPS. Có thể chọn mục tiêu 60 FPS trong Cài đặt. Hiệu năng thực tế phụ thuộc thiết bị.

## Giao tranh đông người ở bản 1.7

Game chuẩn bị mô hình súng, hiệu ứng và âm thanh ngay khi bắt đầu trận. Khi nhiều nhân vật cùng tiếp đất gần bạn, khi có nhiều phát súng cùng lúc hoặc khi máy liên tục trễ khung hình, game ưu tiên nhân vật của bạn và mục tiêu trong tầm nhìn. Bot ở xa dùng mô hình súng đơn giản hơn, cập nhật hoạt ảnh theo lượt và lấy lại chi tiết khi được phóng đại trong kính. Game vẫn mô phỏng mọi bot, đường đạn và sát thương ở 30 bước mỗi giây.

Trong giao tranh đông người, game giảm tầm bóng đổ, cỏ ở xa và hiệu ứng phụ. Âm thanh ưu tiên súng của bạn và các nguồn gần. Ultra tạm hạ xuống tối đa 3072 pixel ngang, có thể giảm thêm theo tải GPU rồi tăng dần khi ổn định. Ở chế độ thường, nếu máy liên tục trễ khung hình, riêng cảnh 3D có thể giảm còn 83% độ phân giải theo mỗi chiều. HUD và tâm ngắm giữ nguyên.

Chạy `bash Scripts/smoke-test.sh` để thử tình huống 16 nhân vật cùng tiếp đất và giao tranh trong 300 bước. Bài thử tăng máu của nhân vật để duy trì tải, đồng thời so sánh 6.000 đường kiểm tra vật cản trên cả hai bản đồ với phép tính đầy đủ. Để đo FPS thực tế, cần chạy trên iPhone.

## Camera và kính ngắm bản 1.6

Camera giữ đường chân trời ngang khi xoay nhiều vòng, kể cả lúc sát tường. Khi vuốt ngang trên nền trận đấu, game bỏ qua độ lệch dọc nhỏ của ngón tay. Vuốt chéo hoặc dọc để đổi độ cao hướng nhìn. Thao tác trên nút bắn vẫn nhận cả những chuyển động nhỏ để ghìm tâm.

Từ cả TPS và FPS, bấm **Ngắm** để nhìn theo trục kính. Khi chuyển từ góc nhìn qua vai, game căn theo điểm giữa màn hình một lần nếu đường ngắm thông thoáng. Tâm ngắm vẫn nằm giữa khung hình khi di chuyển hoặc khi Ultra đổi độ phân giải. Độ giật và độ tản đạn của từng súng vẫn được áp dụng. Lúc thay đạn, camera tạm về góc nhìn đã chọn và tự mở lại kính khi nạp xong nếu bạn vẫn bật **Ngắm**.

| Súng | Kiểu ngắm | Góc nhìn dọc |
| --- | --- | --- |
| Kestrel AR | Kính ống tròn với vạch đỏ | 36° |
| Meridian S9 | Kính phóng đại toàn màn hình với thước chia | 20,5° |
| Pulse SMG | Kính cửa sổ rộng với dấu ngắm xanh | 46° |
| Breaker SG | Vòng tròn đứt đoạn | 51° |
| Vector P7 | Kính nhỏ với chấm đỏ | 48° |

Trong **Training Mode**, thử xoay sát tường, đổi súng khi ngắm, vừa di chuyển vừa bắn, rồi lưu và tiếp tục giữa lúc đang ngắm. Bản lưu trước phiên bản 1.6 vẫn dùng được.

## Đồ họa bản 1.2

**Frostline** có bờ biển, đảo đá, rừng thông và các nhà trạm mái kim loại. **Glass Basin** có vách sa thạch, bụi cây vùng khô, đường sỏi và nhà kho tông nắng ấm. Cây cỏ nhỏ được chia theo ô để chỉ dựng ở gần người xem. Vật liệu, bầu trời và ánh sáng có bảng màu riêng theo từng bản đồ.

Camera TPS tự thu lại gần vật cản và trở về khoảng cách vai khi thoáng. Hướng nhìn bám theo thao tác vuốt và cập nhật ở mỗi khung hình hiển thị. Tâm ngắm cố định giữa màn hình, đạn hội tụ về điểm camera đang ngắm. Tâm chuyển vàng khi vật cản gần che đường bắn từ nhân vật. Camera FPS lấy vị trí mắt từ mô phỏng. Camera nhảy dù nhìn thấp hơn để dễ chọn điểm đáp. Địa hình ngoài rìa, cây cỏ và chi tiết nhà cửa là lớp trình bày dùng cùng tọa độ gameplay và vùng va chạm của các bản trước.

## Súng 3D và Ultra 4K trong bản 1.4

Kho đồ có mô hình 3D xoay được cho cả bảy trang bị. Cùng một mẫu được dùng trong TPS và FPS. Súng có vật liệu riêng, chuyển động giật, các pha hạ súng, rút và gắn băng đạn khi phù hợp. Khi bắn có chớp đầu nòng, khói, vệt đạn ngắn, vỏ đạn và hiệu ứng va chạm. Hiệu ứng gần và xa có mức chi tiết khác nhau để hạn chế tải cho iPhone.

Trong **Cài đặt**, bật **Ultra 4K · 30 FPS** trên thiết bị hỗ trợ để tạo khung dựng hình Metal tối đa 3840 × 2160. iPhone màn hình rộng dùng 3840 pixel ngang, với chiều cao theo tỷ lệ màn hình. SceneKit dựng 3D vào drawable Metal này, sau đó iOS hiển thị ở độ phân giải vật lý của màn hình. HUD vẫn dùng độ phân giải giao diện iPhone. Chế độ mặc định dùng độ phân giải gốc. Ultra tự chuyển về chế độ gốc khi máy quá nóng hoặc bật chế độ nguồn điện thấp. 30 FPS là mục tiêu, hiệu năng cần đo trên máy thật.

## Ống ngắm và Ultra thích ứng ở bản 1.5

Khi dùng **Ngắm** với sniper, camera chuyển vào ống ngắm tròn. Tâm nằm giữa màn hình ở mọi độ phân giải và chuyển vàng khi vật cản che đường bắn. Độ nhạy vuốt trong ống ngắm thấp hơn để chỉnh tâm chính xác. Bạn vẫn có thể kéo nút bắn xuống để ghìm tâm. Trong lúc nạp đạn, game trở về góc nhìn đã chọn.

Ultra dùng thời gian dựng hình và số khung lỡ để điều chỉnh độ phân giải theo bậc, ưu tiên mục tiêu 30 FPS. Chất lượng giảm sớm khi GPU quá tải và tăng lại sau vài giây ổn định. Mức tối đa là 3840 × 2160 trên khung 16:9. Khi tải cao, game giảm chi phí bóng đổ và bớt cỏ ở xa. Nếu máy quá nóng hoặc bật tiết kiệm pin, chế độ dựng hình gốc sẽ thay thế Ultra. FPS thực tế phụ thuộc thiết bị.

Âm thanh súng là hiệu ứng tổng hợp riêng cho game. Mỗi loại có nhiều biến thể, tiếng vang và âm sắc xa trầm hơn. Âm lượng giảm theo khoảng cách, hướng âm di chuyển trái/phải theo góc nhìn và tiếng bắn bị giảm khi có vật cản. Âm thay đạn riêng của sniper và shotgun theo thời lượng hoạt ảnh.

## Đưa source lên GitHub

1. Giải nén ZIP và mở thư mục **SurvivalBattleRoyale**, nơi chứa project Xcode, README và thư mục ẩn `.github`.
2. Tạo repository GitHub trống. Có thể chọn riêng tư. Giữ `.github/workflows/build-ipa.yml` ở gốc repository để GitHub nhận workflow.
3. Mở Terminal, Git Bash hoặc PowerShell trong thư mục source. Thay `OWNER/REPO` bằng repository của bạn, rồi chạy.

   ```sh
   git init -b main
   git add .
   git commit -m "Add Survival Battle Royale VIP"
   git remote add origin https://github.com/OWNER/REPO.git
   git push -u origin main
   ```

Có thể dùng **GitHub Desktop → Add local repository → Publish repository**. Luồng build dùng macOS runner của GitHub. Máy tải source lên có thể chạy Windows hoặc Linux.

## Chạy GitHub Actions và tải IPA

1. Mở repository và chọn **Actions → Build iPhone IPA**. Workflow tự chạy khi push hoặc mở pull request vào `main`. Các lần chạy này xuất bản unsigned.
2. Để chạy thủ công, chọn **Run workflow**, chọn nhánh `main` và chế độ `unsigned`, `auto` hoặc `signed`, rồi xác nhận **Run workflow**.
3. Mở lần chạy hoàn tất. Trong **Artifacts**, tải **Survival-BattleRoyale-VIP-unsigned** hoặc **Survival-BattleRoyale-VIP-signed**. Giải nén ZIP artifact để lấy **Survival-BattleRoyale-VIP.ipa**. Giữ nguyên file IPA.
4. Nếu lần chạy lỗi, xem bước bị lỗi trong job **Release for iOS Device** hoặc tải artifact **ios-build-logs** nếu có. Artifacts được giữ 14 ngày. Tài khoản tải cần quyền đọc repository.

Workflow ưu tiên Xcode 16.4 trên `macos-15` và dùng Xcode mặc định của runner nếu phiên bản đó từ 16 trở lên. Nó chạy kiểm thử mô phỏng, build `Release` cho `generic/platform=iOS` và đóng gói `Payload/SurvivalBattleRoyale.app`. Bước xác minh kiểm tra ZIP, tài nguyên, cấu hình iPhoneOS, deployment target 15.0, Mach-O arm64 và chữ ký trong nhánh signed. SHA-256 của IPA nằm trong log đóng gói.

## Ký IPA và cài lên iPhone

### A. Unsigned IPA

Chọn `unsigned`. Workflow tắt code signing bằng `CODE_SIGNING_ALLOWED=NO`. Nhánh này chạy được khi không có chứng chỉ, profile hoặc tài khoản Apple Developer trả phí. IPA unsigned dùng để kiểm tra hoặc ký lại bằng công cụ hợp lệ với chứng chỉ và provisioning profile của bạn. iPhone thông thường chỉ cài được khi IPA đã có chữ ký và profile hợp lệ.

### B. Ký bằng certificate và profile

Chuẩn bị một chứng chỉ có private key trong file `.p12` có mật khẩu. Dùng provisioning profile Development hoặc Ad Hoc chứa UDID iPhone đích. Tổ chức đủ điều kiện có thể dùng profile In-House theo quyền phân phối của mình. Profile App Store dành cho phân phối qua Apple và không dùng cho luồng cài trực tiếp này.

1. Mở **Settings → Secrets and variables → Actions → Secrets** trong repository và tạo ba secret.

   | Secret | Giá trị |
   | --- | --- |
   | `IOS_CERTIFICATE_BASE64` | Toàn bộ file `.p12` mã hóa Base64 thành một dòng |
   | `IOS_CERTIFICATE_PASSWORD` | Mật khẩu file `.p12` |
   | `IOS_PROVISIONING_PROFILE_BASE64` | Toàn bộ file `.mobileprovision` mã hóa Base64 thành một dòng |

   Có thể dùng Python để mã hóa trên máy của bạn. Dán kết quả trực tiếp vào GitHub Secrets và giữ file gốc, mật khẩu cùng Base64 ngoài repository.

   ```sh
   python -c "import base64,pathlib,sys; print(base64.b64encode(pathlib.Path(sys.argv[1]).read_bytes()).decode())" path/to/file.p12
   python -c "import base64,pathlib,sys; print(base64.b64encode(pathlib.Path(sys.argv[1]).read_bytes()).decode())" path/to/device.mobileprovision
   ```

2. Với profile wildcard, tạo repository variable `IOS_BUNDLE_ID` trong mục **Variables**, ví dụ `com.example.survivalvip`. Bundle ID phải thuộc mẫu của profile. Với profile chỉ định ID, workflow tự lấy ID đó nếu variable được để trống.
3. Chạy thủ công với `signed` để yêu cầu ký. `auto` ký khi đủ ba secret, hoặc xuất IPA unsigned khi thiếu cấu hình. Khi đã đủ secret nhưng chứng chỉ hoặc profile không hợp lệ, job báo lỗi.
4. Tải IPA từ artifact **-signed**. Kiểm tra iPhone chạy iOS 15 trở lên và có UDID thuộc profile khi ký bằng Development hoặc Ad Hoc.
5. Với **Apple Configurator**, kết nối iPhone bằng USB, mở khóa, chọn **Tin cậy** và kéo IPA đã ký vào thiết bị trong Configurator. Trên Windows, dùng công cụ quản lý iPhone hỗ trợ cài IPA đã ký theo Development hoặc Ad Hoc. Thiết bị do tổ chức quản lý có thể nhận ứng dụng qua MDM của tổ chức. Với bản ký Development trên iOS 16 trở lên, bật **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển** nếu iOS yêu cầu.
6. Nếu iOS báo lỗi xác minh, kiểm tra UDID, loại profile, hạn chứng chỉ và việc IPA đến từ artifact **-signed**.

Workflow tạo keychain tạm, kiểm tra chứng chỉ có trong profile và xóa keychain cùng profile khỏi runner sau khi chạy. File chứng chỉ và private key nằm ngoài source.

## Cấu trúc và phát triển

```text
SurvivalBattleRoyale.xcodeproj/       Project Xcode và shared scheme
SurvivalBattleRoyale/
  App/                              Vòng đời, cấu hình và dữ liệu lưu
  Game/                             Mô phỏng, input và đồng hồ trận
  Maps/                             Bản đồ, vật cản và va chạm
  AI/                               Bot đồng đội và đối thủ
  Weapons/                          Cấu hình bảy loại vũ khí
  Characters/                       Mô hình và hoạt ảnh
  Scenes/                           Cảnh SceneKit, ánh sáng và camera
  UI/                               Menu, HUD, minimap và kết quả
  Audio/                            Âm thanh và bộ phát
  Assets.xcassets/                  Key art, biểu tượng và nền khởi động
  Info.plist                        Cấu hình ứng dụng iPhone
  PrivacyInfo.xcprivacy             Khai báo UserDefaults cục bộ
.github/workflows/build-ipa.yml      GitHub Actions
Scripts/                            Kiểm thử, tạo tài nguyên và đóng gói
```

Mở project Xcode và chạy shared scheme **SurvivalBattleRoyale** trên simulator iPhone bằng Xcode 16.4. Build unsigned cục bộ trên macOS bằng `bash Scripts/build-ipa.sh`. Chạy kiểm thử logic bằng `bash Scripts/smoke-test.sh` trên macOS hoặc Linux có Swift. Kiểm thử chạy mã mô phỏng của trò chơi và xác minh nhảy dù, di chuyển, nhặt đồ, bắn, nạp đạn, hồi phục, lưu và khôi phục, vòng bo, kết quả trận, hồi sinh và bot giao chiến. Trên iPhone nên kiểm tra thao tác đa điểm, hai hướng xoay ngang, pause/resume, âm thanh và 30/60 FPS.

Các nhân vật dùng mô hình người 3D có 17 khớp, trang phục nhiều lớp và hai mức chi tiết theo khoảng cách. SceneKit biến dạng lưới theo tư thế chạy, nhảy, nhảy dù, ngồi, nằm và hoạt ảnh cầm trang bị. Giữ `Simulation` làm nguồn dữ liệu gameplay khi thay đổi mô hình hoặc hoạt ảnh. Mã dựng lưới và ghi công MakeHuman nằm trong `Scripts/CharacterArt`. Nếu đổi định dạng save, thêm bước chuyển đổi dữ liệu từ phiên bản trước. Multiplayer, lobby qua mạng và đồng bộ tài khoản nằm ngoài bản offline này.

## Trạng thái xác minh của bản bàn giao

Workflow GitHub Actions kiểm tra mô phỏng, build iOS và kiểm tra camera, ghìm tâm, các pha chuyển tư thế, lưới bản đồ và lưới nhân vật trước khi upload IPA. Kiểm tra thao tác cảm ứng, hoạt ảnh trong trận, hiệu năng và cài đặt bằng chứng chỉ thật trên iPhone vẫn cần thiết bị.

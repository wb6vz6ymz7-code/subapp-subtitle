import SwiftUI
import AVFoundation
import AVKit
import Speech
import UniformTypeIdentifiers
import PhotosUI
import WhisperKit
import Vision

struct Cue: Identifiable {
    let id = UUID()
    var start: Double
    var end: Double
    var text: String
    var speaker: Int = 0
}
struct Speaker: Identifiable {
    let id: Int
    var name: String
    var color: Color
}

struct ContentView: View {
    @State private var cues: [Cue] = []
    @State private var speakers: [Speaker] = [
        Speaker(id: 0, name: "說話者1", color: .white),
        Speaker(id: 1, name: "說話者2", color: .yellow),
        Speaker(id: 2, name: "說話者3", color: .cyan),
        Speaker(id: 3, name: "說話者4", color: .pink)
    ]
    @State private var vocab = ""              // 自訂詞彙，一行一個
    @State private var fontName = "PingFangTC-Semibold"
    @State private var fontSize: Double = 28
    @State private var outline = true
    @State private var bgOpacity: Double = 0.45
    @State private var status = "選一個影片或音訊開始"
    @State private var showPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var model = "breeze"
    @State private var trimStart: Double = 0
    @State private var trimEnd: Double = 0
    @State private var duration: Double = 0
    @State private var now: Double = 0
    @State private var exportedURL: URL?
    @State private var thumbs: [UIImage] = []
    @State private var segments: [(Double, Double)] = []
    @State private var speed: Double = 1
    @State private var volume: Double = 1
    @State private var filterName = "無"
    @State private var brightness: Double = 0
    @State private var contrast: Double = 1
    @State private var saturation: Double = 1
    @State private var fadeIn: Double = 0
    @State private var fadeOut: Double = 0
    @State private var overlayText = ""
    @State private var aspect = "原始"
    @State private var rotate90 = false
    @State private var flipH = false
    @State private var extraClips: [URL] = []
    @State private var extraItems: [PhotosPickerItem] = []
    @State private var bgmURL: URL?
    @State private var bgmVolume: Double = 0.5
    @State private var pipItem: PhotosPickerItem?
    @State private var pipURL: URL?
    @State private var reverse = false
    @State private var showBGM = false
    @StateObject private var mcp = MCPServer()
    @State private var bgMode = "無"
    @State private var bgColor: Color = .black
    @State private var sharpen: Double = 0
    @State private var beauty: Double = 0
    @State private var shake = false
    @State private var zoomIn = false
    @State private var stickerItem: PhotosPickerItem?
    @State private var stickerImg: UIImage?
    @State private var tab = "剪輯"
    @State private var mediaURL: URL?
    @State private var player: AVPlayer?

    let fonts = ["PingFangTC-Regular","PingFangTC-Semibold","PingFangTC-Bold",
                 "Heiti TC","Arial Rounded MT Bold","Helvetica-Bold"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if player == nil {
                    VStack(spacing: 10) {
                        Text("把影片放進來，自動變成繁體中文字幕")
                            .font(.title3.bold()).multilineTextAlignment(.center)
                        Text("影片不會上傳，辨識都在你的手機上 · v2026.12.31 Breeze版")
                            .font(.footnote).foregroundStyle(.secondary)
                        Image(systemName: "film.stack").font(.system(size: 44))
                            .foregroundStyle(.orange)
                    }.padding(.vertical, 22).padding(.horizontal)
                }
                if let player {
                    ZStack(alignment: .bottom) {
                        VideoPlayer(player: player).frame(height: 260)
                        if let cue = cues.first(where: { now >= $0.start && now <= $0.end }) {
                            Text(cue.text)
                                .font(.custom(fontName, size: fontSize * 0.8))
                                .foregroundStyle(speakers[cue.speaker].color)
                                .shadow(color: .black, radius: outline ? 2 : 0)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.black.opacity(bgOpacity))
                                .cornerRadius(6).padding(.bottom, 30)
                        }
                    }.background(Color.white)
                    // 時間軸
                    VStack(spacing: 3) {
                        if !thumbs.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 1) {
                                    ForEach(Array(thumbs.enumerated()), id: \.offset) { i, img in
                                        Image(uiImage: img).resizable().frame(width: 48, height: 34)
                                            .onTapGesture { seek(duration * Double(i) / Double(max(thumbs.count-1,1))) }
                                    }
                                }
                            }.frame(height: 36)
                        }
                        if !cues.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 2) {
                                    ForEach(cues) { cue in
                                        Text(cue.text).font(.caption2).lineLimit(1)
                                            .padding(.horizontal, 5).padding(.vertical, 3)
                                            .background(Color.yellow.opacity(0.9))
                                            .foregroundStyle(.black).cornerRadius(3)
                                            .frame(width: max(46, CGFloat(cue.end - cue.start) * 36))
                                            .onTapGesture { seek(cue.start) }
                                    }
                                }
                            }.frame(height: 24)
                        }
                        Text("\(fmt(now)) / \(fmt(duration))  \(status)")
                            .font(.caption2).foregroundStyle(.gray).lineLimit(1)
                    }.padding(.vertical, 4).background(Color(white: 0.95))
                }
            Form {
                Section("MCP Server") {
                    Toggle("開啟 MCP（port 8765）", isOn: Binding(
                        get: { mcp.running }, set: { _ in mcp.toggle() }))
                    Text("同 WiFi 電腦連 http://手機IP:8765/mcp，工具：app_status / ping。App 切背景會被 iOS 暫停。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("檔案") {
                    PhotosPicker(selection: $photoItem, matching: .videos) {
                        Text("從相簿選影片")
                    }
                    Button("從檔案選影片／音訊") { showPicker = true }
                    Picker("辨識模型（越大越準越慢）", selection: $model) {
                        Text("base 快").tag("base")
                        Text("small 準").tag("small")
                        Text("large-v3 最準 626MB").tag("large-v3-v20240930_626MB")
                        Text("Breeze 台灣口音 約1GB").tag("breeze")
                    }
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                    if let player {
                        ZStack(alignment: .bottom) {
                            VideoPlayer(player: player).frame(height: 220)
                            if let cue = cues.first(where: { now >= $0.start && now <= $0.end }) {
                                Text(cue.text)
                                    .font(.custom(fontName, size: fontSize * 0.8))
                                    .foregroundStyle(speakers[cue.speaker].color)
                                    .shadow(color: .black, radius: outline ? 2 : 0)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.black.opacity(bgOpacity))
                                    .cornerRadius(6).padding(.bottom, 28)
                            }
                        }
                        HStack { Text("剪輯起點 \(fmt(trimStart))")
                            Slider(value: $trimStart, in: 0...max(duration, 0.1)) { _ in seek(trimStart) } }
                        HStack { Text("剪輯終點 \(fmt(trimEnd))")
                            Slider(value: $trimEnd, in: 0...max(duration, 0.1)) { _ in seek(trimEnd) } }
                        if !thumbs.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 2) {
                                    ForEach(Array(thumbs.enumerated()), id: \.offset) { i, img in
                                        Image(uiImage: img).resizable().frame(width: 56, height: 40)
                                            .cornerRadius(4)
                                            .overlay(RoundedRectangle(cornerRadius: 4)
                                                .stroke(abs(now - duration * Double(i) / Double(max(thumbs.count-1,1))) < duration/Double(max(thumbs.count,1))
                                                        ? Color.yellow : Color.clear, lineWidth: 2))
                                            .onTapGesture { seek(duration * Double(i) / Double(max(thumbs.count-1,1))) }
                                    }
                                }
                            }.frame(height: 44)
                        }
                        if !cues.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 3) {
                                    ForEach(cues) { cue in
                                        Text(cue.text).font(.caption2).lineLimit(1)
                                            .padding(.horizontal, 6).padding(.vertical, 4)
                                            .background(speakers[cue.speaker].color.opacity(0.85))
                                            .foregroundStyle(.black).cornerRadius(4)
                                            .frame(width: max(50, CGFloat(cue.end - cue.start) * 40))
                                            .onTapGesture { seek(cue.start) }
                                    }
                                }
                            }
                            Text("↑ 字幕軌（點跳到那句）").font(.caption2).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 18) {
                            ForEach([("scissors","分割"),("textformat","文字"),("music.note","音頻"),
                                     ("wand.and.stars","特效"),("camera.filters","濾鏡"),("crop","比例")], id: \.1) { it in
                                VStack { Image(systemName: it.0); Text(it.1).font(.caption2) }
                            }
                        }
                        HStack {
                            Button("✂️ 在目前位置分割") { splitAtNow() }
                            Button("重置片段") { segments = [] }
                        }
                        ForEach(Array(segments.enumerated()), id: \.offset) { i, seg in
                            HStack {
                                Text("片段\(i+1) \(fmt(seg.0))–\(fmt(seg.1))")
                                Spacer()
                                Button("刪除") { segments.remove(at: i) }.foregroundStyle(.red)
                            }
                        }
                        HStack { Text("速度 \(String(format:"%.2f",speed))x")
                            Slider(value: $speed, in: 0.25...3) }
                        HStack { Text("音量")
                            Slider(value: $volume, in: 0...2) }
                        Picker("濾鏡", selection: $filterName) {
                            ForEach(["無","鮮豔","黑白","暖色","冷色","褪色"], id: \.self) { Text($0).tag($0) }
                        }
                        Section("調色") {
                            HStack { Text("亮度"); Slider(value: $brightness, in: -0.5...0.5) }
                            HStack { Text("對比"); Slider(value: $contrast, in: 0.5...1.5) }
                            HStack { Text("飽和"); Slider(value: $saturation, in: 0...2) }
                        }
                        Section("轉場/畫面") {
                            HStack { Text("淡入秒"); Slider(value: $fadeIn, in: 0...3) }
                            HStack { Text("淡出秒"); Slider(value: $fadeOut, in: 0...3) }
                            Picker("比例", selection: $aspect) {
                                ForEach(["原始","9:16","16:9","1:1","4:3"], id: \.self) { Text($0).tag($0) }
                            }
                            Toggle("旋轉90度", isOn: $rotate90)
                            Toggle("水平翻轉", isOn: $flipH)
                            TextField("標題文字（貼紙）", text: $overlayText)
                        }
                        Section("拼接/音樂/畫中畫") {
                            PhotosPicker(selection: $extraItems, matching: .videos) {
                                Text("加入拼接片段（接在後面）已加 \(extraClips.count) 支")
                            }
                            Button(bgmURL == nil ? "選背景音樂" : "已選背景音樂（點換）") { showBGM = true }
                            HStack { Text("音樂音量"); Slider(value: $bgmVolume, in: 0...1) }
                            PhotosPicker(selection: $pipItem, matching: .videos) {
                                Text(pipURL == nil ? "選畫中畫影片" : "已選畫中畫（點換）")
                            }
                            Toggle("倒放", isOn: $reverse)
                        }
                        Section("去背/摳像") {
                            Picker("模式", selection: $bgMode) {
                                ForEach(["無","人物去背","綠幕摳像","藍幕摳像"], id: \.self) { Text($0).tag($0) }
                            }
                            ColorPicker("背景顏色", selection: $bgColor)
                            Text("人物去背不用綠幕，AI 分割人物；匯出會比較慢")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Section("特效/美顏") {
                            HStack { Text("銳化"); Slider(value: $sharpen, in: 0...2) }
                            HStack { Text("磨皮美顏"); Slider(value: $beauty, in: 0...1) }
                            Toggle("抖動特效", isOn: $shake)
                            Toggle("緩慢放大（關鍵幀）", isOn: $zoomIn)
                            PhotosPicker(selection: $stickerItem, matching: .images) {
                                Text(stickerImg == nil ? "選貼紙圖片" : "已選貼紙（點換）")
                            }
                        }
                        Button("匯出影片（剪輯+字幕+濾鏡）") { exportVideo() }
                        if let exportedURL { ShareLink("分享匯出影片", item: exportedURL) }
                    }
                }
                Section("詞庫（一行一個；自動修正寫 錯字=正確）") {
                    TextEditor(text: $vocab).frame(height: 70)
                }
                Section("字幕樣式") {
                    Picker("字體", selection: $fontName) {
                        ForEach(fonts, id: \.self) { Text($0).tag($0) }
                    }
                    HStack { Text("大小"); Slider(value: $fontSize, in: 16...48)
                             Text("\(Int(fontSize))") }
                    Toggle("黑邊描邊", isOn: $outline)
                    HStack { Text("背景濃度"); Slider(value: $bgOpacity, in: 0...0.9) }
                    Text("預覽字幕 Preview")
                        .font(.custom(fontName, size: fontSize))
                        .foregroundStyle(speakers[0].color)
                        .padding(6)
                        .background(Color.black.opacity(bgOpacity))
                        .cornerRadius(8)
                }
                Section("說話者顏色（每個人可單獨改）") {
                    ForEach($speakers) { $sp in
                        HStack {
                            TextField("名字", text: $sp.name)
                            ColorPicker("", selection: $sp.color)
                        }
                    }
                }
                Section("字幕（點顏色圈換說話者，可改文字）") {
                    ForEach($cues) { $cue in
                        HStack(alignment: .top) {
                            Button {
                                cue.speaker = (cue.speaker + 1) % speakers.count
                            } label: {
                                Circle().fill(speakers[cue.speaker].color)
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(.gray))
                            }
                            VStack(alignment: .leading) {
                                Text("\(fmt(cue.start)) → \(fmt(cue.end)) · \(speakers[cue.speaker].name)")
                                    .font(.caption).foregroundStyle(.secondary)
                                TextField("字幕", text: $cue.text, axis: .vertical)
                                    .onTapGesture { seek(cue.start) }
                                    .foregroundStyle(speakers[cue.speaker].color)
                            }
                        }
                    }
                }
                if !cues.isEmpty {
                    Section("匯出") {
                        ShareLink("匯出 SRT", item: makeSRT())
                        ShareLink("匯出 ASS（帶顏色樣式）", item: makeASS())
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(white: 0.97))
            // 剪映式底部工具列
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach([("scissors","剪輯"),("captions.bubble","字幕"),("music.note","音頻"),
                             ("camera.filters","濾鏡"),("wand.and.stars","特效"),
                             ("person.crop.rectangle","去背"),("gearshape","設定")], id: \.1) { it in
                        Button { tab = it.1 } label: {
                            VStack(spacing: 3) {
                                Image(systemName: it.0).font(.title3)
                                Text(it.1).font(.caption2)
                            }.foregroundStyle(tab == it.1 ? Color.orange : Color.gray)
                        }
                    }
                }.padding(.horizontal, 18).padding(.vertical, 8)
            }.background(Color.white)
            }
            .background(Color(white: 0.97))
            .preferredColorScheme(.light)
            .navigationTitle("你說啥？自動字幕")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                mcp.statusProvider = { status + " 字幕" + String(cues.count) + "句 " + cues.map(\.text).joined(separator: " / ") }
                mcp.commandHandler = { name, args in
                    DispatchQueue.main.async {
                        switch name {
                        case "set_trim":
                            trimStart = args["start"] as? Double ?? trimStart
                            trimEnd = args["end"] as? Double ?? trimEnd
                        case "set_filter": filterName = args["name"] as? String ?? filterName
                        case "set_speed": speed = args["speed"] as? Double ?? speed
                        case "set_title": overlayText = args["text"] as? String ?? overlayText
                        case "export_video": exportVideo()
                        default: break
                        }
                    }
                    return "done: " + name
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                status = "讀取相簿影片…"
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "mov"
                        let tmp = FileManager.default.temporaryDirectory
                            .appendingPathComponent("picked.\(ext)")
                        try? data.write(to: tmp)
                        await MainActor.run { start(tmp) }
                    } else {
                        await MainActor.run { status = "讀不到相簿影片" }
                    }
                }
            }
            .onChange(of: extraItems) { _, items in
                Task { for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let tmp = FileManager.default.temporaryDirectory
                            .appendingPathComponent("clip-\(UUID().uuidString).mov")
                        try? data.write(to: tmp)
                        await MainActor.run { extraClips.append(tmp) }
                    }
                } }
            }
            .onChange(of: pipItem) { _, item in
                guard let item else { return }
                Task { if let data = try? await item.loadTransferable(type: Data.self) {
                    let tmp = FileManager.default.temporaryDirectory
                        .appendingPathComponent("pip-\(UUID().uuidString).mov")
                    try? data.write(to: tmp)
                    await MainActor.run { pipURL = tmp }
                } }
            }
            .onChange(of: stickerItem) { _, item in
                Task { if let data = try? await item?.loadTransferable(type: Data.self) {
                    await MainActor.run { stickerImg = UIImage(data: data) }
                } }
            }
            .fileImporter(isPresented: $showBGM, allowedContentTypes: [.audio]) { r in
                if case .success(let url) = r {
                    _ = url.startAccessingSecurityScopedResource()
                    let tmp = FileManager.default.temporaryDirectory
                        .appendingPathComponent("bgm.\(url.pathExtension)")
                    try? FileManager.default.copyItem(at: url, to: tmp)
                    bgmURL = tmp
                }
            }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: [.movie, .audio]) { r in
                if case .success(let url) = r { start(url) }
            }
        }
    }



    func splitAtNow() {
        if segments.isEmpty { segments = [(trimStart, trimEnd)] }
        for i in segments.indices where now > segments[i].0 + 0.2 && now < segments[i].1 - 0.2 {
            let seg = segments[i]
            segments[i] = (seg.0, now)
            segments.insert((now, seg.1), at: i + 1)
            break
        }
    }
    func makeThumbs(_ asset: AVURLAsset) {
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 160, height: 160)
        let dur = CMTimeGetSeconds(asset.duration)
        let times = (0..<12).map { CMTime(seconds: dur * Double($0) / 11, preferredTimescale: 600) }
        gen.generateCGImagesAsynchronously(forTimes: times.map { NSValue(time: $0) }) { _, img, _, _, _ in
            if let img { DispatchQueue.main.async { thumbs.append(UIImage(cgImage: img)) } }
        }
        thumbs = []
    }
    func ciFilter() -> CIFilter? {
        if brightness != 0 || contrast != 1 || saturation != 1 {
            let f = CIFilter(name: "CIColorControls")
            f?.setValue(brightness, forKey: kCIInputBrightnessKey)
            f?.setValue(contrast, forKey: kCIInputContrastKey)
            f?.setValue(saturation, forKey: kCIInputSaturationKey)
            return f
        }
        switch filterName {
        case "鮮豔": let f = CIFilter(name: "CIColorControls")
            f?.setValue(1.4, forKey: kCIInputSaturationKey); return f
        case "黑白": return CIFilter(name: "CIPhotoEffectMono")
        case "暖色": let f = CIFilter(name: "CITemperatureAndTint")
            f?.setValue(CIVector(x: 7500, y: 0), forKey: "inputTargetNeutral"); return f
        case "冷色": let f = CIFilter(name: "CITemperatureAndTint")
            f?.setValue(CIVector(x: 4500, y: 0), forKey: "inputTargetNeutral"); return f
        case "褪色": return CIFilter(name: "CIPhotoEffectFade")
        default: return nil
        }
    }


    func personCutout(_ img: CIImage, bg: CIColor) -> CIImage {
        let req = VNGeneratePersonSegmentationRequest()
        req.qualityLevel = .balanced
        req.outputPixelFormat = kCVPixelFormatType_OneComponent8
        let handler = VNImageRequestHandler(ciImage: img)
        try? handler.perform([req])
        guard let mask = req.results?.first?.pixelBuffer else { return img }
        var maskImg = CIImage(cvPixelBuffer: mask)
        maskImg = maskImg.transformed(by: CGAffineTransform(
            scaleX: img.extent.width / maskImg.extent.width,
            y: img.extent.height / maskImg.extent.height))
        let bgImg = CIImage(color: bg).cropped(to: img.extent)
        let blend = CIFilter(name: "CIBlendWithMask")
        blend?.setValue(img, forKey: kCIInputImageKey)
        blend?.setValue(bgImg, forKey: kCIInputBackgroundImageKey)
        blend?.setValue(maskImg, forKey: kCIInputMaskImageKey)
        return blend?.outputImage ?? img
    }
    func chromaKey(_ img: CIImage, green: Bool, bg: CIColor) -> CIImage {
        let kernel = CIColorKernel(source: """
        kernel vec4 chroma(__sample s, float green) {
            float key = green > 0.5 ? s.g - max(s.r, s.b) : s.b - max(s.r, s.g);
            float alpha = 1.0 - smoothstep(0.05, 0.25, key);
            return vec4(s.rgb, alpha);
        }
        """)
        guard let kernel,
              let fg = kernel.apply(extent: img.extent,
                  arguments: [img, green ? 1.0 : 0.0]) else { return img }
        let bgImg = CIImage(color: bg).cropped(to: img.extent)
        return fg.composited(over: bgImg)
    }

    func seek(_ t: Double) {
        player?.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                     toleranceBefore: .zero, toleranceAfter: .zero)
        now = t
    }

    // 匯出：剪輯範圍 + 字幕燒進畫面（依說話者顏色/樣式）
    func exportVideo() {
        guard let mediaURL else { return }
        status = "匯出影片中…"
        let asset = AVURLAsset(url: mediaURL)
        let comp = AVMutableComposition()
        let segs = segments.isEmpty ? [(trimStart, max(trimEnd, trimStart + 0.1))] : segments
        var cursor = CMTime.zero
        for seg in segs {
            let range = CMTimeRange(start: CMTime(seconds: seg.0, preferredTimescale: 600),
                                    end: CMTime(seconds: seg.1, preferredTimescale: 600))
            for type in [AVMediaType.video, .audio] {
                if let src = asset.tracks(withMediaType: type).first {
                    let dst = comp.tracks(withMediaType: type).first
                        ?? comp.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)
                    if let dst {
                        try? dst.insertTimeRange(range, of: src, at: cursor)
                        if type == .video { dst.preferredTransform = src.preferredTransform }
                    }
                }
            }
            let scaled = CMTimeMultiplyByFloat64(range.duration, multiplier: 1.0 / speed)
            if speed != 1 {
                for track in comp.tracks {
                    track.scaleTimeRange(CMTimeRange(start: cursor, duration: range.duration), toDuration: scaled)
                }
            }
            cursor = CMTimeAdd(cursor, scaled)
        }
        // 拼接片段
        for clip in extraClips {
            let a = AVURLAsset(url: clip)
            let r = CMTimeRange(start: .zero, duration: a.duration)
            for type in [AVMediaType.video, .audio] {
                if let src = a.tracks(withMediaType: type).first,
                   let dst = comp.tracks(withMediaType: type).first {
                    try? dst.insertTimeRange(r, of: src, at: cursor)
                }
            }
            cursor = CMTimeAdd(cursor, a.duration)
        }
        // 背景音樂
        if let bgmURL {
            let a = AVURLAsset(url: bgmURL)
            if let src = a.tracks(withMediaType: .audio).first,
               let dst = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let len = min(CMTimeGetSeconds(a.duration), CMTimeGetSeconds(comp.duration))
                try? dst.insertTimeRange(CMTimeRange(start: .zero,
                    duration: CMTime(seconds: len, preferredTimescale: 600)), of: src, at: .zero)
            }
        }
        // 畫中畫
        var pipTrack: AVMutableCompositionTrack?
        if let pipURL {
            let a = AVURLAsset(url: pipURL)
            if let src = a.tracks(withMediaType: .video).first,
               let dst = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let len = min(CMTimeGetSeconds(a.duration), CMTimeGetSeconds(comp.duration))
                try? dst.insertTimeRange(CMTimeRange(start: .zero,
                    duration: CMTime(seconds: len, preferredTimescale: 600)), of: src, at: .zero)
                pipTrack = dst
            }
        }
        guard let vtrack = comp.tracks(withMediaType: .video).first else { status = "沒有影像軌"; return }
        let size = vtrack.naturalSize
        let vc: AVMutableVideoComposition
        if ciFilter() != nil || bgMode != "無" || sharpen > 0 || beauty > 0 || shake || zoomIn {
            let mode = bgMode; let bg = CIColor(color: UIColor(bgColor))
            let sharpenVal = sharpen; let beautyVal = beauty
            let shakeOn = shake; let zoomOn = zoomIn
            let f = ciFilter()
            vc = AVMutableVideoComposition(asset: comp) { req in
                var img = req.sourceImage
                if mode == "人物去背" {
                    img = personCutout(img, bg: bg)
                } else if mode == "綠幕摳像" || mode == "藍幕摳像" {
                    img = chromaKey(img, green: mode == "綠幕摳像", bg: bg)
                }
                if let f {
                    f.setValue(img, forKey: kCIInputImageKey)
                    img = f.outputImage ?? img
                }
                if sharpenVal > 0 {
                    let sf = CIFilter(name: "CISharpenLuminance")
                    sf?.setValue(img, forKey: kCIInputImageKey)
                    sf?.setValue(sharpenVal, forKey: kCIInputSharpnessKey)
                    img = sf?.outputImage ?? img
                }
                if beautyVal > 0 {
                    let blur = CIFilter(name: "CIGaussianBlur")
                    blur?.setValue(img, forKey: kCIInputImageKey)
                    blur?.setValue(8.0, forKey: kCIInputRadiusKey)
                    if let blurred = blur?.outputImage {
                        let blend = CIFilter(name: "CIDissolveTransition")
                        blend?.setValue(img, forKey: kCIInputImageKey)
                        blend?.setValue(blurred.cropped(to: img.extent), forKey: kCIInputTargetImageKey)
                        blend?.setValue(beautyVal * 0.6, forKey: kCIInputTimeKey)
                        img = blend?.outputImage?.cropped(to: img.extent) ?? img
                    }
                }
                if shakeOn {
                    let t = req.compositionTime.seconds
                    let dx = sin(t * 40) * 12, dy = cos(t * 47) * 12
                    img = img.transformed(by: CGAffineTransform(translationX: dx, y: dy))
                        .cropped(to: req.sourceImage.extent)
                }
                if zoomOn {
                    let total = max(req.compositionTime.seconds, 0)
                    let scale = 1.0 + min(total * 0.02, 0.3)
                    let c = req.sourceImage.extent
                    img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale)
                        .concatenating(CGAffineTransform(
                            translationX: c.width * (1 - scale) / 2,
                            y: c.height * (1 - scale) / 2))).cropped(to: c)
                }
                req.finish(with: img, context: nil)
            }
        } else {
            vc = AVMutableVideoComposition()
        }
        var rs = CGSize(width: abs(size.width), height: abs(size.height))
        if rotate90 { rs = CGSize(width: rs.height, height: rs.width) }
        switch aspect {
        case "9:16": rs = CGSize(width: rs.height * 9 / 16, height: rs.height)
        case "16:9": rs = CGSize(width: rs.width, height: rs.width * 9 / 16)
        case "1:1": let m = min(rs.width, rs.height); rs = CGSize(width: m, height: m)
        case "4:3": rs = CGSize(width: rs.height * 4 / 3, height: rs.height)
        default: break
        }
        vc.renderSize = rs
        vc.frameDuration = CMTime(value: 1, timescale: 30)
        let inst = AVMutableVideoCompositionInstruction()
        inst.timeRange = CMTimeRange(start: .zero, duration: comp.duration)
        let layerInst = AVMutableVideoCompositionLayerInstruction(assetTrack: vtrack)
        var tr = vtrack.preferredTransform
        if flipH { tr = tr.concatenating(CGAffineTransform(scaleX: -1, y: 1)) }
        if rotate90 { tr = tr.concatenating(CGAffineTransform(rotationAngle: .pi / 2)) }
        layerInst.setTransform(tr, at: .zero)
        if fadeIn > 0 { layerInst.setOpacityRamp(fromStartOpacity: 0, toEndOpacity: 1,
            timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: fadeIn, preferredTimescale: 600))) }
        if fadeOut > 0 {
            let d = CMTimeGetSeconds(comp.duration)
            layerInst.setOpacityRamp(fromStartOpacity: 1, toEndOpacity: 0,
                timeRange: CMTimeRange(start: CMTime(seconds: max(d - fadeOut, 0), preferredTimescale: 600),
                                       duration: CMTime(seconds: fadeOut, preferredTimescale: 600)))
        }
        inst.layerInstructions = [layerInst]
        if let pipTrack {
            let pipInst = AVMutableVideoCompositionLayerInstruction(assetTrack: pipTrack)
            let ps = pipTrack.naturalSize
            let scale = (abs(size.width) * 0.35) / max(abs(ps.width), 1)
            pipInst.setTransform(CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: abs(size.width) * 0.62,
                                                 y: abs(size.height) * 0.05)), at: .zero)
            inst.layerInstructions.append(pipInst)
        }
        if ciFilter() == nil && bgMode == "無" && sharpen == 0 && beauty == 0 && !shake && !zoomIn { vc.instructions = [inst] }
        // 字幕圖層
        let parent = CALayer(); parent.frame = CGRect(origin: .zero, size: vc.renderSize)
        let videoLayer = CALayer(); videoLayer.frame = parent.frame
        parent.addSublayer(videoLayer)
        for cue in cues where cue.end > trimStart && cue.start < trimEnd {
            let tl = CATextLayer()
            tl.string = cue.text
            tl.font = CTFontCreateWithName(fontName as CFString, fontSize * 2, nil)
            tl.fontSize = fontSize * 2
            tl.alignmentMode = .center
            tl.isWrapped = true
            tl.foregroundColor = UIColor(speakers[cue.speaker].color).cgColor
            tl.backgroundColor = UIColor.black.withAlphaComponent(bgOpacity).cgColor
            tl.shadowColor = UIColor.black.cgColor
            tl.shadowOpacity = outline ? 1 : 0
            tl.shadowRadius = 3
            let w = vc.renderSize.width * 0.9
            tl.frame = CGRect(x: (vc.renderSize.width - w) / 2, y: vc.renderSize.height * 0.06,
                              width: w, height: fontSize * 3)
            tl.beginTime = AVCoreAnimationBeginTimeAtZero + max(cue.start - trimStart, 0)
            tl.duration = min(cue.end, trimEnd) - max(cue.start, trimStart)
            tl.fillMode = .forwards
            parent.addSublayer(tl)
        }
        if !overlayText.isEmpty {
            let tl = CATextLayer()
            tl.string = overlayText
            tl.fontSize = 64; tl.alignmentMode = .center
            tl.foregroundColor = UIColor.white.cgColor
            tl.shadowColor = UIColor.black.cgColor; tl.shadowOpacity = 1; tl.shadowRadius = 4
            tl.frame = CGRect(x: 0, y: vc.renderSize.height * 0.85,
                              width: vc.renderSize.width, height: 90)
            tl.beginTime = AVCoreAnimationBeginTimeAtZero
            tl.duration = CMTimeGetSeconds(comp.duration)
            parent.addSublayer(tl)
        }
        if let stickerImg {
            let sl = CALayer()
            sl.contents = stickerImg.cgImage
            sl.frame = CGRect(x: vc.renderSize.width * 0.72, y: vc.renderSize.height * 0.72,
                              width: vc.renderSize.width * 0.24, height: vc.renderSize.width * 0.24)
            sl.beginTime = AVCoreAnimationBeginTimeAtZero
            sl.duration = CMTimeGetSeconds(comp.duration)
            parent.addSublayer(sl)
        }
        vc.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer, in: parent)
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("edited-\(UUID().uuidString).mp4")
        guard let exp = AVAssetExportSession(asset: comp,
              presetName: AVAssetExportPresetHighestQuality) else { return }
        if let atrack = comp.tracks(withMediaType: .audio).first {
            let mix = AVMutableAudioMix()
            let params = AVMutableAudioMixInputParameters(track: atrack)
            params.setVolume(Float(volume), at: .zero)
            var allParams = [params]
            let audioTracks = comp.tracks(withMediaType: .audio)
            if audioTracks.count > 1 {
                let bp = AVMutableAudioMixInputParameters(track: audioTracks[1])
                bp.setVolume(Float(bgmVolume), at: .zero)
                allParams.append(bp)
            }
            mix.inputParameters = allParams
            exp.audioMix = mix
        }
        exp.outputURL = out; exp.outputFileType = .mp4; exp.videoComposition = vc
        exp.exportAsynchronously {
            DispatchQueue.main.async {
                if exp.status == .completed { exportedURL = out; status = "匯出完成" }
                else { status = "匯出失敗：\(exp.error?.localizedDescription ?? "")" }
            }
        }
    }

    func fmt(_ t: Double) -> String {
        String(format: "%02d:%05.2f", Int(t)/60, t.truncatingRemainder(dividingBy: 60))
    }

    func start(_ url: URL) {
        _ = url.startAccessingSecurityScopedResource()
        let local = FileManager.default.temporaryDirectory
            .appendingPathComponent("input-\(UUID().uuidString).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)")
        try? FileManager.default.copyItem(at: url, to: local)
        let url = FileManager.default.fileExists(atPath: local.path) ? local : url
        mediaURL = url
        player = AVPlayer(url: url)
        let asset = AVURLAsset(url: url)
        duration = CMTimeGetSeconds(asset.duration)
        trimStart = 0; trimEnd = duration
        player?.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
                                       queue: .main) { t in now = CMTimeGetSeconds(t) }
        makeThumbs(asset)
        status = "抽音軌中…"
        extractAudio(url) { audioURL in
            guard let audioURL else {
                DispatchQueue.main.async { status = "這個檔案沒有音軌" }; return
            }
            whisper(amplify(audioURL))
        }
    }

    func extractAudio(_ url: URL, done: @escaping (URL?) -> Void) {
        let asset = AVURLAsset(url: url)
        guard !asset.tracks(withMediaType: .audio).isEmpty else { done(nil); return }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio-\(UUID().uuidString).m4a")
        guard let exp = AVAssetExportSession(asset: asset,
              presetName: AVAssetExportPresetAppleM4A) else { done(url); return }
        exp.outputURL = out
        exp.outputFileType = .m4a
        exp.exportAsynchronously {
            done(exp.status == .completed ? out : url)
        }
    }


    // 把音量放大再辨識（教室影片聲音通常太小）
    func amplify(_ url: URL) -> URL {
        guard let file = try? AVAudioFile(forReading: url) else { return url }
        let fmt = file.processingFormat
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt,
              frameCapacity: AVAudioFrameCount(file.length)) else { return url }
        do { try file.read(into: buf) } catch { return url }
        if let ch = buf.floatChannelData {
            // 先找峰值再放大到接近滿格，避免原本就大聲的影片被硬放大 6 倍削波失真
            var peak: Float = 0
            for c in 0..<Int(fmt.channelCount) {
                for i in 0..<Int(buf.frameLength) {
                    peak = max(peak, abs(ch[c][i]))
                }
            }
            let gain: Float = peak > 0.001 ? min(6, 0.89 / peak) : 1
            if gain != 1 {
                for c in 0..<Int(fmt.channelCount) {
                    for i in 0..<Int(buf.frameLength) {
                        ch[c][i] = max(-1, min(1, ch[c][i] * gain))
                    }
                }
            }
        }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("loud-\(UUID().uuidString).wav")
        guard let w = try? AVAudioFile(forWriting: out, settings: fmt.settings) else { return url }
        do { try w.write(from: buf) } catch { return url }
        return out
    }


    func whisper(_ url: URL) {
        Task {
            await MainActor.run { status = "下載/載入 Whisper 模型（第一次要下載，small 約 240MB）…" }
            do {
                let pipe = model == "breeze"
                    ? try await WhisperKit(WhisperKitConfig(
                        modelRepo: "fredchu/breeze-asr-25-whisperkit-coreml"))
                    : try await WhisperKit(WhisperKitConfig(model: model))
                await MainActor.run { status = "Whisper 辨識中…" }
                // 自訂詞彙要用 promptTokens 餵給 Whisper，否則填了也沒作用；
                // prompt 用繁體中文寫，順便讓輸出偏向繁體而不是簡體
                let words = vocab.split(separator: "\n")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                var prompt = "以下是繁體中文的字幕。"
                if !words.isEmpty {
                    prompt += "會出現這些詞彙：" + words.joined(separator: "、") + "。"
                }
                let promptTokens = pipe.tokenizer?.encode(text: prompt)
                let opts = DecodingOptions(temperature: 0, language: "zh", usePrefillPrompt: true, skipSpecialTokens: true, wordTimestamps: true, promptTokens: promptTokens, compressionRatioThreshold: 2.4, logProbThreshold: -1.0, noSpeechThreshold: 0.6)
                let results = try await pipe.transcribe(audioPath: url.path, decodeOptions: opts)
                let segs = results.flatMap(\.segments)
                await MainActor.run {
                    let fixes = vocab.split(separator: "\n").compactMap { line -> (String,String)? in
                        let parts = line.split(separator: "=")
                        return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
                    }
                    cues = segs.map { seg in
                        var t = seg.text.trimmingCharacters(in: .whitespaces)
                        for (wrong, right) in fixes { t = t.replacingOccurrences(of: wrong, with: right) }
                        return Cue(start: Double(seg.start), end: Double(seg.end), text: t)
                    }
                        .filter { !$0.text.isEmpty }
                    status = cues.isEmpty ? "Whisper 也聽不到人聲" : "完成，共 \(cues.count) 句。點顏色圈指定說話者。"
                }
            } catch {
                await MainActor.run { status = "Whisper 失敗：\(error.localizedDescription)，改用內建辨識…" }
                recognize(url)
            }
        }
    }

    func recognize(_ url: URL) { recognize(url, locales: ["zh-TW","zh-CN","en-US"]) }

    func recognize(_ url: URL, locales: [String]) {
        DispatchQueue.main.async { status = "辨識中…" }
        SFSpeechRecognizer.requestAuthorization { auth in
            guard auth == .authorized else {
                DispatchQueue.main.async { status = "沒給語音辨識權限" }; return
            }
            guard let first = locales.first,
                  let rec = SFSpeechRecognizer(locale: Locale(identifier: first)) else { return }
            let req = SFSpeechURLRecognitionRequest(url: url)
            req.shouldReportPartialResults = true
            req.taskHint = .dictation
            req.contextualStrings = vocab.split(separator: "\n").map(String.init)
            var got = false
            rec.recognitionTask(with: req) { res, err in
                DispatchQueue.main.async {
                    if let res {
                        got = true
                        cues = makeCues(res.bestTranscription.segments)
                        status = res.isFinal
                            ? "完成，共 \(cues.count) 句。點顏色圈指定說話者。"
                            : "辨識中…已 \(cues.count) 句"
                    } else if let err, !got {
                        if locales.count > 1 {
                            status = "換語言再試（\(locales[1])）…"
                            recognize(url, locales: Array(locales.dropFirst()))
                        } else {
                            status = "失敗 code=\((err as NSError).code)：這支影片的聲音辨識不到，換有人近距離清楚說話的影片試"
                        }
                    }
                }
            }
        }
    }

    // 依停頓切句；說話者先全歸 0，之後點圈切換
    // 注意：iOS 內建 Speech 沒有說話者分離(diarization)，
    // 要全自動分人需接 WhisperKit + pyannote 模型（見 README）
    func makeCues(_ segs: [SFTranscriptionSegment]) -> [Cue] {
        var out: [Cue] = []; var buf: [SFTranscriptionSegment] = []
        func flush() {
            guard let f = buf.first, let l = buf.last else { return }
            out.append(Cue(start: f.timestamp, end: l.timestamp + l.duration,
                           text: buf.map(\.substring).joined()))
            buf = []
        }
        for s in segs {
            if let last = buf.last,
               s.timestamp - (last.timestamp + last.duration) > 0.7 { flush() }
            buf.append(s)
            if buf.map(\.substring).joined().count > 24 { flush() }
        }
        flush(); return out
    }

    func makeSRT() -> String {
        cues.enumerated().map { i, c in
            "\(i+1)\n\(srtTime(c.start)) --> \(srtTime(c.end))\n\(c.text)\n"
        }.joined(separator: "\n")
    }
    func srtTime(_ t: Double) -> String {
        let ms = Int(t * 1000)
        return String(format: "%02d:%02d:%02d,%03d",
                      ms/3600000, ms/60000%60, ms/1000%60, ms%1000)
    }
    func makeASS() -> String {
        var s = "[Script Info]\nScriptType: v4.00+\nPlayResX: 1920\nPlayResY: 1080\n\n"
        s += "[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, BackColour, Bold, Outline, Shadow, Alignment, MarginV\n"
        for sp in speakers {
            s += "Style: \(sp.name),\(fontName),\(Int(fontSize)*2),\(assColor(sp.color)),&H00000000,&H\(String(format:"%02X",Int((1-bgOpacity)*255)))000000,-1,\(outline ? 3 : 0),0,2,40\n"
        }
        s += "\n[Events]\nFormat: Layer, Start, End, Style, Text\n"
        for c in cues {
            s += "Dialogue: 0,\(assTime(c.start)),\(assTime(c.end)),\(speakers[c.speaker].name),\(c.text)\n"
        }
        return s
    }
    func assTime(_ t: Double) -> String {
        let cs = Int(t * 100)
        return String(format: "%d:%02d:%02d.%02d", cs/360000, cs/6000%60, cs/100%60, cs%100)
    }
    func assColor(_ c: Color) -> String {
        let u = UIColor(c); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        u.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "&H00%02X%02X%02X", Int(b*255), Int(g*255), Int(r*255))
    }
}

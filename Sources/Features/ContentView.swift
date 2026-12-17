
import SwiftUI
import UIKit
import PhotosUI
import AVKit
import AVFoundation
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var player: AVPlayer?
    @State private var selectedName = "Chưa chọn ảnh hoặc video"
    @State private var isVideo = false
    @State private var isPlaying = false
    @State private var loopObserver: NSObjectProtocol?
    @State private var aspectMode = "Fit"

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.055, green: 0.065, blue: 0.09)
                    .ignoresSafeArea()

                VStack(spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("VCam Studio")
                                .font(.largeTitle.bold())
                                .foregroundStyle(.white)

                            Text("Trình phát nguồn hình ảnh ảo")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                        }

                        Spacer()

                        Image(systemName: "camera.aperture")
                            .font(.system(size: 30))
                            .foregroundStyle(.cyan)
                    }

                    preview

                    VStack(spacing: 12) {
                        PhotosPicker(
                            selection: $pickerItem,
                            matching: .any(of: [.images, .videos])
                        ) {
                            Label(
                                "Chọn ảnh hoặc video",
                                systemImage: "photo.on.rectangle.angled"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(
                                Color.cyan,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                            .foregroundStyle(.black)
                        }
                        .onChange(of: pickerItem) { _, item in
                            Task {
                                await load(item)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                togglePlayback()
                            } label: {
                                Label(
                                    isPlaying ? "Tạm dừng" : "Phát",
                                    systemImage: isPlaying
                                        ? "pause.fill" : "play.fill"
                                )
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    .white.opacity(0.10),
                                    in: RoundedRectangle(cornerRadius: 12)
                                )
                            }
                            .disabled(!isVideo)

                            Button {
                                restart()
                            } label: {
                                Label(
                                    "Phát lại",
                                    systemImage: "arrow.counterclockwise"
                                )
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    .white.opacity(0.10),
                                    in: RoundedRectangle(cornerRadius: 12)
                                )
                            }
                            .disabled(!isVideo)
                        }
                        .foregroundStyle(.white)

                        HStack {
                            Text("Cách hiển thị")
                                .foregroundStyle(.white.opacity(0.8))

                            Spacer()

                            Picker("Cách hiển thị", selection: $aspectMode) {
                                Text("Vừa khung").tag("Fit")
                                Text("Lấp đầy").tag("Fill")
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 190)
                        }
                        .padding(.top, 4)

                        HStack {
                            Image(systemName: isVideo ? "video.fill" : "photo.fill")
                                .foregroundStyle(.cyan)

                            Text(selectedName)
                                .lineLimit(1)
                                .foregroundStyle(.white.opacity(0.8))

                            Spacer()
                        }
                        .font(.footnote)
                    }
                    .padding(16)
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 20)
                    )

                    Text("VCam Studio chỉ hiển thị ảnh/video bên trong ứng dụng. iOS không cho phép ứng dụng IPA thông thường thay camera hệ thống trong Messenger, Zalo, FaceTime hoặc ứng dụng khác.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.55))
                        .multilineTextAlignment(.center)

                    Spacer(minLength: 0)
                }
                .padding()
            }
            .preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear {
                removeLoopObserver()
                player?.pause()
            }
        }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22)
                .fill(Color.black)

            if let player, isVideo {
                VideoPlayer(player: player)
                    .aspectRatio(
                        contentMode: aspectMode == "Fit" ? .fit : .fill
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22))

            } else if let selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .aspectRatio(
                        contentMode: aspectMode == "Fit" ? .fit : .fill
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22))

            } else {
                VStack(spacing: 12) {
                    Image(systemName: "video.badge.plus")
                        .font(.system(size: 48))
                        .foregroundStyle(.cyan.opacity(0.8))

                    Text("Chưa có nguồn hình ảnh")
                        .foregroundStyle(.white.opacity(0.7))

                    Text("Chọn ảnh hoặc video để bắt đầu")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 390)
        .clipped()
        .overlay(alignment: .topLeading) {
            Text("PREVIEW")
                .font(.caption2.bold())
                .tracking(1.2)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.6), in: Capsule())
                .padding(12)
        }
    }

    @MainActor
    private func load(_ item: PhotosPickerItem?) async {
        guard let item else { return }

        removeLoopObserver()
        player?.pause()
        player = nil
        selectedImage = nil
        isVideo = false
        isPlaying = false

        if let movie = try? await item.loadTransferable(
            type: VideoTransfer.self
        ) {
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(
                    movie.url.pathExtension.isEmpty
                        ? "mov" : movie.url.pathExtension
                )

            do {
                try FileManager.default.copyItem(
                    at: movie.url,
                    to: destination
                )

                let newPlayer = AVPlayer(url: destination)

                player = newPlayer
                isVideo = true
                isPlaying = true
                selectedName = destination.lastPathComponent

                addLoopObserver(for: newPlayer)
                newPlayer.play()
                return

            } catch {
                selectedName = "Không thể tải video"
            }
        }

        if let data = try? await item.loadTransferable(type: Data.self),
           let image = UIImage(data: data) {

            selectedImage = image
            isVideo = false
            isPlaying = false
            selectedName = "Ảnh đã chọn"

        } else {
            selectedName = "Không đọc được tệp"
        }
    }

    private func togglePlayback() {
        guard let player else { return }

        if isPlaying {
            player.pause()
        } else {
            player.play()
        }

        isPlaying.toggle()
    }

    private func restart() {
        guard let player else { return }

        player.seek(to: .zero)
        player.play()
        isPlaying = true
    }

    private func addLoopObserver(for player: AVPlayer) {
        removeLoopObserver()

        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { _ in
            player.seek(to: .zero)
            player.play()
        }
    }

    private func removeLoopObserver() {
        if let observer = loopObserver {
            NotificationCenter.default.removeObserver(observer)
            loopObserver = nil
        }
    }
}

struct VideoTransfer: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            VideoTransfer(url: received.file)
        }
    }
}

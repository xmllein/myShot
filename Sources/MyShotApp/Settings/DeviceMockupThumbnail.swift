import SwiftUI

/// Crisp SwiftUI vector thumbnail matching each `DeviceFrameStyle` for the 3-column Mockup Gallery.
struct DeviceMockupThumbnail: View {
    let style: DeviceFrameStyle

    private var wallpaper: LinearGradient {
        LinearGradient(
            colors: style.wallpaperColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        Group {
            switch style {
            case .macBookAir13:
                macBookShape(hasNotch: false, isMidnight: false, isSpaceGray: true, width: 88, height: 54, baseH: 5)
            case .macBookAirM2:
                macBookShape(hasNotch: true, isMidnight: true, isSpaceGray: false, width: 88, height: 55, baseH: 5)
            case .macBookPro14:
                macBookShape(hasNotch: true, isMidnight: false, isSpaceGray: false, width: 92, height: 57, baseH: 6.5)
            case .macBookPro16:
                macBookShape(hasNotch: true, isMidnight: false, isSpaceGray: false, width: 98, height: 60, baseH: 6.5)
            case .iMac24:
                iMacShape
            case .studioDisplay:
                studioDisplayShape
            case .iPhonePro:
                iPhoneShape
            case .iPadPro:
                iPadShape
            case .macWindow:
                macWindowShape
            case .none:
                gradientCardShape
            }
        }
        .frame(height: 74)
    }

    private func macBookShape(
        hasNotch: Bool,
        isMidnight: Bool,
        isSpaceGray: Bool,
        width: CGFloat,
        height: CGFloat,
        baseH: CGFloat
    ) -> some View {
        let baseColor: Color = isMidnight
            ? Color(red: 0.22, green: 0.26, blue: 0.34)
            : (isSpaceGray ? Color(white: 0.56) : Color(white: 0.80))

        return VStack(spacing: 0) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(Color(white: 0.08))
                    .frame(width: width, height: height)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .stroke(baseColor.opacity(0.9), lineWidth: 1.0)
                    )

                RoundedRectangle(cornerRadius: 2.0, style: .continuous)
                    .fill(wallpaper)
                    .padding(hasNotch ? 3.5 : 4.5)
                    .frame(width: width, height: height)

                if hasNotch {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(Color(white: 0.08))
                        .frame(width: 13, height: 3.5)
                        .padding(.top, 3.0)
                } else {
                    Circle()
                        .fill(Color(white: 0.35))
                        .frame(width: 2.2, height: 2.2)
                        .padding(.top, 1.5)
                }
            }

            // Aluminum base
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: baseH * 0.45, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [baseColor.opacity(0.85), baseColor, baseColor.opacity(0.82)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: width * 1.18, height: baseH)
                Capsule()
                    .fill(Color.black.opacity(0.24))
                    .frame(width: width * 0.16, height: 2)
            }
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1.5)
        }
    }

    private var iMacShape: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(wallpaper)
                    .padding(.top, 3)
                    .padding(.horizontal, 3)
                    .background(Color(white: 0.96))
                Rectangle()
                    .fill(Color(red: 0.74, green: 0.85, blue: 0.93))
                    .frame(height: 10)
            }
            .frame(width: 86, height: 55)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.black.opacity(0.12), lineWidth: 0.7)
            )
            .shadow(color: .black.opacity(0.15), radius: 3, y: 1.5)

            Rectangle()
                .fill(Color(red: 0.68, green: 0.80, blue: 0.90))
                .frame(width: 17, height: 12)
            Capsule()
                .fill(Color(red: 0.74, green: 0.85, blue: 0.93))
                .frame(width: 28, height: 2.5)
        }
    }

    private var studioDisplayShape: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color(white: 0.08))
                    .frame(width: 86, height: 52)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .stroke(Color(white: 0.76), lineWidth: 1)
                    )
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(wallpaper)
                    .padding(3.5)
                    .frame(width: 86, height: 52)
            }
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1.5)

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.76), Color(white: 0.88), Color(white: 0.74)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 16, height: 15)
            Capsule()
                .fill(Color(white: 0.78))
                .frame(width: 26, height: 2.5)
        }
    }

    private var iPhoneShape: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(white: 0.08))
                .frame(width: 34, height: 68)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color(red: 0.60, green: 0.59, blue: 0.56), lineWidth: 1.4)
                )
                .shadow(color: .black.opacity(0.22), radius: 3, y: 1.5)

            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(wallpaper)
                .padding(2.8)
                .frame(width: 34, height: 68)

            Capsule()
                .fill(Color.black)
                .frame(width: 10, height: 3)
                .padding(.top, 5.5)
        }
    }

    private var iPadShape: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(Color(white: 0.08))
                .frame(width: 78, height: 56)
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .stroke(Color(white: 0.68), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1.5)

            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(wallpaper)
                .padding(4.5)
                .frame(width: 78, height: 56)
        }
    }

    private var macWindowShape: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 4.5, height: 4.5)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 4.5, height: 4.5)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 4.5, height: 4.5)
                Spacer()
            }
            .padding(.horizontal, 5)
            .frame(height: 11)
            .background(Color(white: 0.18))

            Rectangle()
                .fill(wallpaper)
        }
        .frame(width: 84, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.black.opacity(0.18), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
    }

    private var gradientCardShape: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(wallpaper)
                .frame(width: 88, height: 58)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.white.opacity(0.92))
                .frame(width: 60, height: 36)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        }
    }
}

import SwiftUI
import UIKit

struct WebAppIconView: View {
    let iconSymbol: String
    let themeColorHex: String
    let customIconData: Data?
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            if let data = customIconData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
            } else {
                let base = Color(hex: themeColorHex)
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [base.opacity(0.95), base.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: iconSymbol)
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    )
            }
        }
        .shadow(color: Color(hex: themeColorHex).opacity(0.28), radius: 8, y: 4)
    }
}

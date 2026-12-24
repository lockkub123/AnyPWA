import SwiftUI

struct FloatingControlPill: View {
    @Bindable var settings: AppSettings
    let onTap: () -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false

    private let pillSize: CGFloat = 38
    private let edgeInset: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let baseX = settings.pillOnRightEdge
                ? w - pillSize / 2 - edgeInset
                : pillSize / 2 + edgeInset
            let baseY = max(pillSize, min(h - pillSize, h * CGFloat(settings.pillYRatio)))

            let displayX = max(pillSize / 2 + edgeInset, min(w - pillSize / 2 - edgeInset, baseX + dragOffset.width))
            let displayY = max(pillSize + 24, min(h - pillSize - 24, baseY + dragOffset.height))

            Button(action: onTap) {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                        )
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: pillSize, height: pillSize)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            .opacity(isDragging ? 0.96 : settings.pillOpacity)
            .scaleEffect(isDragging ? 1.12 : 1.0)
            .position(x: displayX, y: displayY)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        isDragging = true
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        let finalX = baseX + value.translation.width
                        let finalY = baseY + value.translation.height
                        let clampedY = max(pillSize + 24, min(h - pillSize - 24, finalY))

                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            settings.pillOnRightEdge = finalX >= w / 2
                            settings.pillYRatio = Double(clampedY / max(1, h))
                            dragOffset = .zero
                            isDragging = false
                        }
                    }
            )
            .animation(.easeInOut(duration: 0.2), value: isDragging)
        }
        .ignoresSafeArea(.keyboard)
    }
}

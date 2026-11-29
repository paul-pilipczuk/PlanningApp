import SwiftUI

struct FloatingNavigationBar: View {
    let selectedTab: PlanningTab
    let isCollapsed: Bool
    let onSelect: (PlanningTab) -> Void
    let onExpand: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { proxy in
            let layout = FloatingNavigationLayout(containerWidth: proxy.size.width)
            ZStack(alignment: .leading) {
                if isCollapsed {
                    Button(action: onExpand) {
                        Image(systemName: selectedTab.systemImage)
                            .font(.system(size: 23, weight: .medium))
                            .frame(width: 60, height: 60)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Expand navigation")
                    .accessibilityValue(selectedTab.title)
                    .accessibilityHint("Shows Active, Completed, Archived, and Settings.")
                    .accessibilityIdentifier("navigation.expand")
                    .transition(.opacity)
                } else {
                    HStack(spacing: FloatingNavigationLayout.spacing) {
                        ForEach(PlanningTab.allCases) { tab in
                            tabButton(tab)
                        }
                    }
                    .padding(FloatingNavigationLayout.padding)
                    .frame(width: layout.containerWidth, height: 72)
                    .background(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.10))
                            .frame(width: layout.selectionWidth, height: 60)
                            .offset(x: layout.selectionOffset(for: selectedTab))
                            .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: selectedTab)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: isCollapsed ? 60 : layout.containerWidth, height: isCollapsed ? 60 : 72)
            .modifier(FloatingControlSurface(shape: Capsule(), interactive: isCollapsed))
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.86), value: isCollapsed)
        }
        // Keep overlay bounds stable while the visible bar changes shape.
        .frame(height: 76)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Navigation")
        .accessibilityIdentifier("navigation.bar")
    }

    private func tabButton(_ tab: PlanningTab) -> some View {
        Button {
            onSelect(tab)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 21, weight: .medium))
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(tab.title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Capsule())

        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab.rawValue)")
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.systemImage)
        }
    }
}

/// The system supplies the Clear/Tinted treatment of regular glass on iOS 26.
struct FloatingControlSurface<Surface: Shape>: ViewModifier {
    let shape: Surface
    var interactive = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content.background(Color(uiColor: .secondarySystemBackground), in: shape)
                .overlay { shape.stroke(Color(uiColor: .separator), lineWidth: 1).allowsHitTesting(false) }
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(interactive), in: shape)
        } else {
            content.background(.thickMaterial, in: shape)
                .background(.background.opacity(0.85), in: shape)
                .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
        }
    }
}

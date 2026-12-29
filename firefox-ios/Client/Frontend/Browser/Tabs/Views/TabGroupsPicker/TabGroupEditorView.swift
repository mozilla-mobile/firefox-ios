// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import SwiftUI

struct TabGroupEditorView: ThemeableView {
    private enum UX {
        static let contentSpacing: CGFloat = 16
        static let verticalPadding: CGFloat = 8
        static let gridSpacing: CGFloat = 24
        static let gridColumnCount = 5
        static let buttonSize: CGFloat = 44
        static let buttonSymbolSize: CGFloat = 24
        static let titleInset: CGFloat = 56
        static let groupIconSize: CGFloat = 96
        static let groupSymbolSize: CGFloat = 72
        static let nameFieldHeight: CGFloat = 52
        static let cardCornerRadius: CGFloat = 26
        static let selectionRingSize: CGFloat = 58
        static let selectionRingWidth: CGFloat = 3
    }

    struct IconOption: Identifiable {
        let id: String
        let localizedName: String

        var icon: TabGroupIcon { .acorn(id) }
    }

    static let iconOptions = [
        IconOption(id: StandardImageIdentifiers.Large.tabStackFill,
                   localizedName: String.TabGroups.IconNames.Default),
        IconOption(id: StandardImageIdentifiers.Large.listFill,
                   localizedName: String.TabGroups.IconNames.List),
        IconOption(id: StandardImageIdentifiers.Large.dataClearanceFill,
                   localizedName: String.TabGroups.IconNames.Fire),
        IconOption(id: StandardImageIdentifiers.Large.bookmarkFill,
                   localizedName: String.TabGroups.IconNames.Star),
        IconOption(id: StandardImageIdentifiers.Large.lightningFill,
                   localizedName: String.TabGroups.IconNames.Bolt),
        IconOption(id: StandardImageIdentifiers.Large.heartFill,
                   localizedName: String.TabGroups.IconNames.Heart),
        IconOption(id: StandardImageIdentifiers.Large.sponsoredStarFill,
                   localizedName: String.TabGroups.IconNames.Sparkles),
        IconOption(id: StandardImageIdentifiers.Large.lightbulbFill,
                   localizedName: String.TabGroups.IconNames.Lightbulb),
        IconOption(id: StandardImageIdentifiers.Large.cloudFill,
                   localizedName: String.TabGroups.IconNames.Cloud),
        IconOption(id: StandardImageIdentifiers.Large.smileyFill,
                   localizedName: String.TabGroups.IconNames.Smiley),
        IconOption(id: StandardImageIdentifiers.Large.pawPrintFill,
                   localizedName: String.TabGroups.IconNames.Paw),
        IconOption(id: StandardImageIdentifiers.Large.homeFill,
                   localizedName: String.TabGroups.IconNames.House),
        IconOption(id: StandardImageIdentifiers.Large.briefcaseFill,
                   localizedName: String.TabGroups.IconNames.Briefcase),
        IconOption(id: StandardImageIdentifiers.Large.graduationCapFill,
                   localizedName: String.TabGroups.IconNames.Education),
        IconOption(id: StandardImageIdentifiers.Large.bookFill,
                   localizedName: String.TabGroups.IconNames.Book),
        IconOption(id: StandardImageIdentifiers.Large.planeFill,
                   localizedName: String.TabGroups.IconNames.Plane),
        IconOption(id: StandardImageIdentifiers.Large.carFill,
                   localizedName: String.TabGroups.IconNames.Car),
        IconOption(id: StandardImageIdentifiers.Large.mapFill,
                   localizedName: String.TabGroups.IconNames.Map),
        IconOption(id: StandardImageIdentifiers.Large.shoppingCartFill,
                   localizedName: String.TabGroups.IconNames.Cart),
        IconOption(id: StandardImageIdentifiers.Large.walletFill,
                   localizedName: String.TabGroups.IconNames.Wallet),
        IconOption(id: StandardImageIdentifiers.Large.popcornFill,
                   localizedName: String.TabGroups.IconNames.Popcorn),
        IconOption(id: StandardImageIdentifiers.Large.soccerBall,
                   localizedName: String.TabGroups.IconNames.Field),
        IconOption(id: StandardImageIdentifiers.Large.barbellFill,
                   localizedName: String.TabGroups.IconNames.Dumbbell),
        IconOption(id: StandardImageIdentifiers.Large.videoGameControllerFill,
                   localizedName: String.TabGroups.IconNames.Controller),
        IconOption(id: StandardImageIdentifiers.Large.listenToPage,
                   localizedName: String.TabGroups.IconNames.Headphones),
        IconOption(id: StandardImageIdentifiers.Large.paletteFill,
                   localizedName: String.TabGroups.IconNames.ArtPalette),
        IconOption(id: StandardImageIdentifiers.Large.imageFill,
                   localizedName: String.TabGroups.IconNames.Image),
        IconOption(id: StandardImageIdentifiers.Large.flowerFill,
                   localizedName: String.TabGroups.IconNames.Flower),
        IconOption(id: StandardImageIdentifiers.Large.hammerFill,
                   localizedName: String.TabGroups.IconNames.Hammer),
        IconOption(id: StandardImageIdentifiers.Large.usersFill,
                   localizedName: String.TabGroups.IconNames.People),
        IconOption(id: StandardImageIdentifiers.Large.bedFill,
                   localizedName: String.TabGroups.IconNames.Bed),
        IconOption(id: StandardImageIdentifiers.Large.whatsNewFill,
                   localizedName: String.TabGroups.IconNames.Gift),
        IconOption(id: StandardImageIdentifiers.Large.partyPopperFill,
                   localizedName: String.TabGroups.IconNames.PartyPopper),
        IconOption(id: StandardImageIdentifiers.Large.activity,
                   localizedName: String.TabGroups.IconNames.PulseLine),
        IconOption(id: StandardImageIdentifiers.Large.chartFill,
                   localizedName: String.TabGroups.IconNames.Chart)
    ]

    private let telemetry: TabGroupsTelemetry
    let isEditing: Bool
    let onCancel: () -> Void
    let onSave: (String, TabGroupIcon, CodableColor) -> Void
    let windowUUID: WindowUUID
    let themeManager: ThemeManager
    @State var theme: Theme

    var shouldUsePrivateOverride: Bool { true }
    var shouldBeInPrivateTheme: Bool { false }

    @FocusState private var isNameFocused: Bool
    @State private var name: String
    @State private var icon: TabGroupIcon
    @State private var color: CodableColor

    init(windowUUID: WindowUUID,
         themeManager: ThemeManager,
         name: String = "",
         icon: TabGroupIcon = TabGroup.defaultIcon,
         color: CodableColor = TabGroupColorPalette.defaultColor,
         isEditing: Bool = false,
         telemetry: TabGroupsTelemetry = TabGroupsTelemetry(),
         onCancel: @escaping () -> Void,
         onSave: @escaping (String, TabGroupIcon, CodableColor) -> Void) {
        self.isEditing = isEditing
        self.windowUUID = windowUUID
        self.themeManager = themeManager
        self.theme = themeManager.resolveTheme(for: windowUUID, privateOverride: false)
        self.telemetry = telemetry
        self.onCancel = {
            telemetry.editorCancelled(isEditing: isEditing)
            onCancel()
        }
        self.onSave = onSave
        _name = State(initialValue: name)
        _icon = State(initialValue: icon)
        _color = State(initialValue: color)
    }

    var body: some View {
        editorContent
            .background(Color(colors.layer1).ignoresSafeArea())
            .listenToThemeChanges(in: self, theme: $theme)
            .onAppear { isNameFocused = !isEditing }
    }

    /// On iOS 26 the cards scroll under a softly blurred header with glass buttons.
    @ViewBuilder
    private var editorContent: some View {
        if #available(iOS 26.0, *) {
            cards(topPadding: UX.verticalPadding)
                .safeAreaBar(edge: .top) {
                    header.padding(.top, UX.verticalPadding)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            VStack(spacing: UX.contentSpacing) {
                header
                cards(topPadding: 0)
            }
            .padding(.top, UX.verticalPadding)
        }
    }

    private func cards(topPadding: CGFloat) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: UX.contentSpacing) {
                nameCard
                colorCard
                iconCard
            }
            .padding(.horizontal, UX.contentSpacing)
            .padding(.top, topPadding)
            .padding(.bottom, UX.contentSpacing)
        }
        .simultaneousGesture(DragGesture().onChanged { _ in isNameFocused = false })
    }

    private var colors: ThemeColourPalette { theme.colors }
    private var cardBackground: Color { Color(theme.isNova ? colors.layerSurfaceMedium : colors.layer2) }

    private var hasValidName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var selectedColor: Color { Color(TabGroupColorPalette.color(for: color, theme: theme)) }
    private var isDefaultColor: Bool { TabGroupColorPalette.isDefault(color) }
    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: UX.gridSpacing), count: UX.gridColumnCount)
    }

    private var saveIconColor: Color {
        guard hasValidName else { return Color(colors.iconDisabled) }
        guard isDefaultColor else { return Color(colors.iconOnColor) }
        return Color(colors.iconPrimary)
    }

    func save() {
        guard hasValidName else { return }
        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), icon, color)
    }

    func pickerColor(for color: CodableColor) -> UIColor {
        guard !TabGroupColorPalette.isDefault(color) else {
            return theme.type.getInterfaceStyle() == .dark ? colors.iconPrimary : colors.iconSecondary
        }
        return TabGroupColorPalette.color(for: color, theme: theme)
    }

    private var header: some View {
        ZStack {
            Text(isEditing ? String.TabGroups.EditTabGroupTitle : String.TabGroups.NewTabGroupTitle)
                .font(.headline)
                .foregroundStyle(Color(colors.textPrimary))
                .padding(.horizontal, UX.titleInset)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: onCancel) {
                    Image(StandardImageIdentifiers.Large.cross)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: UX.buttonSymbolSize, height: UX.buttonSymbolSize)
                        .foregroundStyle(Color(colors.iconSecondary))
                        .frame(width: UX.buttonSize, height: UX.buttonSize)
                        .editorButtonBackground(tint: nil, fallback: Color(colors.layer3))
                }
                .accessibilityLabel(String.CancelString)
                Spacer()
                Button(action: save) {
                    Image(StandardImageIdentifiers.Large.checkmark)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: UX.buttonSymbolSize, height: UX.buttonSymbolSize)
                        .foregroundStyle(saveIconColor)
                        .frame(width: UX.buttonSize, height: UX.buttonSize)
                        .editorButtonBackground(tint: hasValidName ? selectedColor : nil, fallback: Color(colors.layer3))
                }
                .disabled(!hasValidName)
                .accessibilityLabel(String.TabGroups.Accessibility.DoneButton)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Editor.saveButton)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, UX.contentSpacing)
        .padding(.vertical, UX.verticalPadding)
    }

    private var nameCard: some View {
        VStack(spacing: UX.contentSpacing) {
            Image(uiImage: icon.image)
                .resizable()
                .scaledToFit()
                .frame(width: UX.groupSymbolSize, height: UX.groupSymbolSize)
                .foregroundStyle(isDefaultColor ? Color(colors.iconSecondary) : Color(colors.iconOnColor))
                .frame(width: UX.groupIconSize, height: UX.groupIconSize)
                .background(isDefaultColor ? Color(colors.layer1) : selectedColor, in: Circle())
                .accessibilityHidden(true)
            TextField("", text: $name, prompt: Text(String.TabGroups.GroupName).foregroundColor(Color(colors.textDisabled)))
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(colors.textPrimary))
                .multilineTextAlignment(.center)
                .padding(.horizontal, UX.contentSpacing)
                .frame(minHeight: UX.nameFieldHeight)
                .background(Color(colors.layer3), in: Capsule())
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($isNameFocused)
                .onSubmit { isNameFocused = false }
                .accessibilityLabel(String.TabGroups.Accessibility.GroupNameRequired)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Editor.nameField)
        }
        .padding(UX.contentSpacing)
        .frame(maxWidth: .infinity)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: UX.cardCornerRadius))
    }

    private var colorCard: some View {
        let selectedID = TabGroupColorPalette.optionID(for: color)
        return LazyVGrid(columns: gridColumns, spacing: UX.gridSpacing) {
            ForEach(TabGroupColorPalette.options) { option in
                Button {
                    color = option.color
                } label: {
                    Circle()
                        .fill(Color(pickerColor(for: option.color)))
                        .overlay {
                            if option.id == TabGroupColorPalette.defaultID {
                                Color(colors.layer1)
                                    .frame(width: UX.buttonSize / 2, height: UX.buttonSize)
                                    .frame(width: UX.buttonSize, alignment: .trailing)
                                    .rotationEffect(.degrees(45))
                            }
                        }
                        .clipShape(Circle())
                        .frame(width: UX.buttonSize, height: UX.buttonSize)
                        .overlay { selectionRing(isSelected: selectedID == option.id) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.localizedName)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Editor.color(option.id))
                .accessibilityAddTraits(selectedID == option.id ? .isSelected : [])
            }
        }
        .padding(UX.contentSpacing)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: UX.cardCornerRadius))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String.TabGroups.Accessibility.GroupColor)
    }

    private var iconCard: some View {
        LazyVGrid(columns: gridColumns, spacing: UX.gridSpacing) {
            ForEach(Self.iconOptions) { option in
                Button {
                    icon = option.icon
                } label: {
                    Image(uiImage: option.icon.image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: UX.buttonSymbolSize, height: UX.buttonSymbolSize)
                        .foregroundStyle(Color(colors.iconSecondary))
                        .frame(width: UX.buttonSize, height: UX.buttonSize)
                        .background(Color(colors.layer3), in: Circle())
                        .overlay { selectionRing(isSelected: icon == option.icon) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.localizedName)
                .accessibilityIdentifier(AccessibilityIdentifiers.TabGroups.Editor.icon(option.id))
                .accessibilityAddTraits(icon == option.icon ? .isSelected : [])
            }
        }
        .padding(UX.contentSpacing)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: UX.cardCornerRadius))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String.TabGroups.Accessibility.GroupIcon)
    }

    @ViewBuilder
    private func selectionRing(isSelected: Bool) -> some View {
        if isSelected {
            Circle()
                .strokeBorder(Color(pickerColor(for: color)), lineWidth: UX.selectionRingWidth)
                .frame(width: UX.selectionRingSize, height: UX.selectionRingSize)
        }
    }
}

private extension View {
    @ViewBuilder
    func editorButtonBackground(tint: Color?, fallback: Color) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? .regular.interactive(), in: Circle())
        } else {
            background(tint ?? fallback, in: Circle())
        }
    }
}

extension TabGroupIcon {
    private static let fallbackSymbolName = "square.stack.fill"

    var image: UIImage {
        let image: UIImage?
        switch self {
        case .acorn(let name):
            image = UIImage(named: name)
        case .sfSymbol(let name):
            image = UIImage(systemName: Self.systemImageName(name),
                            withConfiguration: UIImage.SymbolConfiguration(weight: .semibold))
        }
        return (image ?? UIImage(named: StandardImageIdentifiers.Large.tabStackFill) ?? UIImage())
            .withRenderingMode(.alwaysTemplate)
    }

    static func systemImageName(_ name: String,
                                isAvailable: (String) -> Bool = { UIImage(systemName: $0) != nil }) -> String {
        guard !isAvailable(name) else {
            return name
        }
        let fallbackName: String
        switch name {
        case "rectangle.portrait.on.rectangle.portrait.angled.fill":
            fallbackName = "rectangle.fill.on.rectangle.angled.fill"
        case "soccerball":
            fallbackName = "sportscourt.fill"
        case "popcorn.fill":
            fallbackName = "film.fill"
        case "dumbbell.fill":
            fallbackName = "figure.walk"
        case "party.popper.fill":
            fallbackName = "wand.and.stars"
        case "camera.macro":
            fallbackName = "leaf.fill"
        case "sparkles.2":
            fallbackName = "sparkles"
        case "headphones.over.ear":
            fallbackName = "headphones"
        case "wallet.bifold.fill":
            fallbackName = "wallet.pass.fill"
        default:
            return Self.fallbackSymbolName
        }
        return isAvailable(fallbackName) ? fallbackName : Self.fallbackSymbolName
    }

    @MainActor
    func badgeImage(color: UIColor) -> UIImage {
        let presetID = CodableColor(uiColor: color).flatMap { TabGroupColorPalette.optionID(for: $0) }
        let isColoredPreset = presetID != nil && presetID != TabGroupColorPalette.defaultID
        let asset = UIImageAsset()
        let format = UIGraphicsImageRendererFormat.default()
        let scale = UITraitCollection(displayScale: format.scale)
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: style), scale])
            let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20), format: format).image { _ in
                color.resolvedColor(with: traits).setFill()
                UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 20, height: 20)).fill()
                let glyphColor = isColoredPreset ? UIColor.white : Self.badgeGlyphColor(background: color, traits: traits)
                self.image.withTintColor(glyphColor, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: 4, y: 4, width: 12, height: 12))
            }
            asset.register(image.withRenderingMode(.alwaysOriginal), with: traits)
        }
        return asset.image(with: UITraitCollection(traitsFrom: [.current, scale]))
    }

    private static func badgeGlyphColor(background: UIColor, traits: UITraitCollection) -> UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard background.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return .white
        }
        var backdrop: CGFloat = traits.userInterfaceStyle == .dark ? 0 : 1
        UIColor.systemBackground.resolvedColor(with: traits).getWhite(&backdrop, alpha: nil)
        let channels = [red, green, blue].map { component in
            let composited = min(max(component, 0), 1) * alpha + backdrop * (1 - alpha)
            return composited <= 0.04045 ? composited / 12.92 : pow((composited + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        let blackContrast = (luminance + 0.05) / 0.05
        let whiteContrast = 1.05 / (luminance + 0.05)
        return blackContrast >= whiteContrast ? .black : .white
    }
}

extension CodableColor {
    var swiftUIColor: Color { Color(uiColor: uiColor) }
}

extension TabGroupEditorView {
    func present(in router: Router) {
        let host = UIHostingController(rootView: self)
        host.modalPresentationStyle = .pageSheet
        host.sheetPresentationController?.detents = [.large()]
        telemetry.editorOpened(isEditing: isEditing)
        router.present(host, animated: true) { [telemetry, isEditing] in
            telemetry.editorCancelled(isEditing: isEditing)
        }
    }
}

#if DEBUG
@MainActor
private func previewThemeManager(isDark: Bool = false) -> ThemeManager {
    let identifier = "TabGroupEditorPreview"
    let defaults = UserDefaults(suiteName: "\(identifier)-\(UUID().uuidString)") ?? .standard
    let manager = DefaultThemeManager(userDefaults: defaults,
                                      sharedContainerIdentifier: identifier,
                                      isNovaDesignOnClosure: { true })
    manager.setSystemTheme(isOn: false)
    manager.setManualTheme(to: isDark ? .dark : .light)
    return manager
}

#Preview("New group") {
    TabGroupEditorView(windowUUID: UUID(),
                       themeManager: previewThemeManager(),
                       onCancel: {},
                       onSave: { _, _, _ in })
}

#Preview("Edit group") {
    TabGroupEditorView(windowUUID: UUID(),
                       themeManager: previewThemeManager(),
                       name: "Houses",
                       icon: .acorn(StandardImageIdentifiers.Large.homeFill),
                       color: TabGroupColorPalette.options.first { $0.id == "blue" }?.color
                        ?? TabGroupColorPalette.defaultColor,
                       isEditing: true,
                       onCancel: {},
                       onSave: { _, _, _ in })
}

#Preview("Default color in dark mode") {
    TabGroupEditorView(windowUUID: UUID(),
                       themeManager: previewThemeManager(isDark: true),
                       name: "Houses",
                       isEditing: true,
                       onCancel: {},
                       onSave: { _, _, _ in })
        .preferredColorScheme(.dark)
}
#endif

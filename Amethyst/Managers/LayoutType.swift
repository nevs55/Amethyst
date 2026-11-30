//
//  LayoutManager.swift
//  Amethyst
//
//  Created by Ian Ynda-Hummel on 5/15/16.
//  Copyright © 2016 Ian Ynda-Hummel. All rights reserved.
//

import AppKit

extension FileManager {
    func layoutsDirectory() throws -> URL {
        let applicationSupportDirectory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let layoutsDirectory = applicationSupportDirectory
            .appendingPathComponent("Amethyst", isDirectory: true)
            .appendingPathComponent("Layouts", isDirectory: true)

        if !FileManager.default.fileExists(atPath: layoutsDirectory.path, isDirectory: nil) {
            try FileManager.default.createDirectory(
                at: layoutsDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }

        return layoutsDirectory
    }

    func layoutFile(key: String) throws -> URL {
        let layoutsDirectory = try self.layoutsDirectory()
        return layoutsDirectory.appendingPathComponent("\(key).js")
    }
}

enum LayoutType<Window: WindowType> {
    enum Error: Swift.Error {
        case unknownLayout
    }

    case grid, equalColumns, equalRows
    case mainLeftGrid, topPair, mainBelow
    case tall
    case tallRight
    case wide
    case twoPane
    case twoPaneRight
    case threeColumnLeft
    case threeColumnMiddle
    case threeColumnRight
    case fourColumnLeft
    case fourColumnRight
    case fullscreen
    case column
    case row
    case floating
    case widescreenTallLeft
    case widescreenTallRight
    case binarySpacePartitioning

    case custom(key: String)
    case saved(key: String)

    static var standardLayouts: [LayoutType<Window>] {
        return [
            .tall,
            .tallRight,
            .wide,
            .twoPane,
            .twoPaneRight,
            .threeColumnLeft,
            .threeColumnMiddle,
            .threeColumnRight,
            .fourColumnLeft,
            .fourColumnRight,
            .fullscreen,
            .column,
            .row,
            .floating,
            .widescreenTallLeft,
            .widescreenTallRight,
            .binarySpacePartitioning,
            .grid, .equalColumns, .equalRows
        ] + desktopLayouts
    }

    static var desktopLayouts: [Self] { [.mainLeftGrid, .topPair, .mainBelow] }

    private var menuGroup: String {
        switch self {
        case .tall, .tallRight, .wide, .twoPane, .twoPaneRight, .widescreenTallLeft, .widescreenTallRight:
            return "Main Pane"
        case .threeColumnLeft, .threeColumnMiddle, .threeColumnRight, .fourColumnLeft, .fourColumnRight, .column, .row:
            return "Columns and Rows"
        case .grid, .equalColumns, .equalRows:
            return "Equal Tiles"
        case .mainLeftGrid, .topPair, .mainBelow:
            return "Desktop"
        case .binarySpacePartitioning:
            return "Partitioning"
        case .fullscreen, .floating:
            return "Fullscreen and Floating"
        case .custom:
            return "Custom"
        case .saved:
            return "Saved Layouts"
        }
    }

    static func addMenuItem(_ item: NSMenuItem, forKey key: String, to menu: NSMenu) {
        item.image = LayoutPreview.image(for: key)
        let name = from(key: key).menuGroup
        let group: NSMenu
        if let existing = menu.item(withTitle: name)?.submenu {
            group = existing
        } else {
            group = NSMenu(title: name)
            let parent = menu.addItem(withTitle: name, action: nil, keyEquivalent: "")
            parent.submenu = group
        }
        group.addItem(item)
        if item.state == .on { menu.item(withTitle: name)?.state = .on }
    }

    var key: String {
        switch self {
        case .grid: return GridLayout<Window>.layoutKey
        case .equalColumns: return EqualColumnsLayout<Window>.layoutKey
        case .equalRows: return EqualRowsLayout<Window>.layoutKey
        case .mainLeftGrid, .topPair, .mainBelow: return layoutClass.layoutKey
        case .tall:
            return "tall"
        case .tallRight:
            return "tall-right"
        case .wide:
            return "wide"
        case .twoPane:
            return "two-pane"
        case .twoPaneRight:
            return "two-pane-right"
        case .threeColumnLeft:
            return "3column-left"
        case .threeColumnMiddle:
            return "middle-wide"
        case .threeColumnRight:
            return "3column-right"
        case .fourColumnLeft:
            return "4column-left"
        case .fourColumnRight:
            return "4column-right"
        case .fullscreen:
            return "fullscreen"
        case .column:
            return "column"
        case .row:
            return "row"
        case .floating:
            return "floating"
        case .widescreenTallLeft:
            return "widescreen-tall"
        case .widescreenTallRight:
            return "widescreen-tall-right"
        case .binarySpacePartitioning:
            return "bsp"
        case .custom(let key), .saved(let key):
            return key
        }
    }

    var layoutClass: Layout<Window>.Type {
        switch self {
        case .grid: return GridLayout<Window>.self
        case .equalColumns: return EqualColumnsLayout<Window>.self
        case .equalRows: return EqualRowsLayout<Window>.self
        case .mainLeftGrid: return MainLeftGridLayout<Window>.self
        case .topPair: return TopPairLayout<Window>.self
        case .mainBelow: return MainBelowLayout<Window>.self
        case .tall:
            return TallLayout<Window>.self
        case .tallRight:
            return TallRightLayout<Window>.self
        case .wide:
            return WideLayout<Window>.self
        case .twoPane:
            return TwoPaneLayout<Window>.self
        case .twoPaneRight:
            return TwoPaneRightLayout<Window>.self
        case .threeColumnLeft:
            return ThreeColumnLeftLayout<Window>.self
        case .threeColumnMiddle:
            return ThreeColumnMiddleLayout<Window>.self
        case .threeColumnRight:
            return ThreeColumnRightLayout<Window>.self
        case .fourColumnLeft:
            return FourColumnLeftLayout<Window>.self
        case .fourColumnRight:
            return FourColumnRightLayout<Window>.self
        case .fullscreen:
            return FullscreenLayout<Window>.self
        case .column:
            return ColumnLayout<Window>.self
        case .row:
            return RowLayout<Window>.self
        case .floating:
            return FloatingLayout<Window>.self
        case .widescreenTallLeft:
            return WidescreenTallLayoutLeft<Window>.self
        case .widescreenTallRight:
            return WidescreenTallLayoutRight<Window>.self
        case .binarySpacePartitioning:
            return BinarySpacePartitioningLayout<Window>.self
        case .custom:
            return CustomLayout<Window>.self
        case .saved:
            return SavedDesktopLayout<Window>.self
        }
    }

    static func from(key: String) -> LayoutType<Window> {
        switch key {
        case GridLayout<Window>.layoutKey: return .grid
        case EqualColumnsLayout<Window>.layoutKey: return .equalColumns
        case EqualRowsLayout<Window>.layoutKey: return .equalRows
        case MainLeftGridLayout<Window>.layoutKey: return .mainLeftGrid
        case TopPairLayout<Window>.layoutKey: return .topPair
        case MainBelowLayout<Window>.layoutKey: return .mainBelow
        case "tall":
            return .tall
        case "tall-right":
            return .tallRight
        case "wide":
            return .wide
        case "two-pane":
            return .twoPane
        case "two-pane-right":
            return .twoPaneRight
        case "3column-left":
            return .threeColumnLeft
        case "middle-wide":
            return .threeColumnMiddle
        case "3column-right":
            return .threeColumnRight
        case "4column-left":
            return .fourColumnLeft
        case "4column-right":
            return .fourColumnRight
        case "fullscreen":
            return .fullscreen
        case "column":
            return .column
        case "row":
            return .row
        case "floating":
            return .floating
        case "widescreen-tall":
            return .widescreenTallLeft
        case "widescreen-tall-right":
            return .widescreenTallRight
        case "bsp":
            return .binarySpacePartitioning
        default:
            if key.hasPrefix("saved-desktop-"), UUID(uuidString: String(key.dropFirst("saved-desktop-".count))) != nil {
                return .saved(key: key)
            }
            return .custom(key: key)
        }
    }

    static func layoutForKey(_ layoutKey: String, configuration: UserConfiguration = .shared) -> Layout<Window>? {
        let type = LayoutType<Window>.from(key: layoutKey)

        if case .saved = type {
            return configuration.savedDesktops.first { $0.key == layoutKey }.map { SavedDesktopLayout<Window>($0) }
        }
        guard case .custom = type else {
            return type.layoutClass.init()
        }

        do {
            let layoutFile = try FileManager.default.layoutFile(key: layoutKey)

            guard FileManager.default.fileExists(atPath: layoutFile.path) else {
                return nil
            }

            return CustomLayout<Window>(key: layoutKey, fileURL: layoutFile)
        } catch {
            return nil
        }
    }

    static func layoutNameForKey(_ layoutKey: String) -> String? {
        let type = LayoutType<Window>.from(key: layoutKey)

        if case .saved = type {
            return UserConfiguration.shared.savedDesktops.first { $0.key == layoutKey }?.name
        }
        guard case .custom = type else {
            return type.layoutClass.layoutName
        }

        return layoutForKey(layoutKey)?.layoutName
    }

    static func standardLayoutClasses() -> [Layout<Window>.Type] {
        return standardLayouts.compactMap { $0.layoutClass }
    }

    // Returns a list of (key, name) pairs
    static func availableLayoutStrings() -> [(key: String, name: String)] {
        var layoutTypes = standardLayouts
            .compactMap { $0.layoutClass }
            .map { ($0.layoutKey, $0.layoutName) }
        layoutTypes.append(contentsOf: UserConfiguration.shared.savedDesktops.map { ($0.key, $0.name) })

        do {
            let layoutsDirectory = try FileManager.default.layoutsDirectory()
            let customLayoutFiles = try FileManager.default.contentsOfDirectory(
                at: layoutsDirectory,
                includingPropertiesForKeys: nil,
                options: []
            ).filter { $0.pathExtension == "js" }

            let customLayouts = customLayoutFiles
                .map { $0.deletingPathExtension().lastPathComponent }
                .compactMap { key in layoutNameForKey(key).map { (key, $0) } }
            layoutTypes.append(contentsOf: customLayouts)
        } catch {
            log.error("failed to parse custom layouts")
        }

        return layoutTypes
    }

    static func layoutsWithConfiguration(_ userConfiguration: UserConfiguration) -> [Layout<Window>] {
        let layoutKeys: [String] = userConfiguration.layoutKeys()
        let layouts = layoutKeys.map { layoutKey -> Layout<Window>? in
            guard let layout = LayoutType.layoutForKey(layoutKey, configuration: userConfiguration) else {
                log.warning("Unrecognized layout key \(layoutKey)")
                return nil
            }

            return layout
        }

        return layouts.compactMap { $0 }
    }

    static func encoded(layout: Layout<Window>) throws -> Data {
        return try JSONEncoder().encode(layout)
    }

    static func decoded(data: Data, key: String) throws -> Layout<Window> {
        let layoutType = LayoutType<Window>.from(key: key)
        let decoder = JSONDecoder()
        return try decoder.decode(layoutType.layoutClass, from: data)
    }
}

//
//  QuickSettingViewController.swift
//  iina
//
//  Created by lhc on 12/8/16.
//  Copyright © 2016 lhc. All rights reserved.
//

import Cocoa

fileprivate let ui = UIHelper.shared


extension SidebarViewController.TabType {
  static let layout = SidebarViewController.TabType(0, "layout", .sf("paintbrush.fill")!)
  static let video = SidebarViewController.TabType(1, "video", .sf("photo")!)
  static let audio = SidebarViewController.TabType(2, "audio", .sf("waveform")!)
  static let sub = SidebarViewController.TabType(3, "sub", .sf("captions.bubble.fill")!)
  // Cleedek
  static let skipIntro = SidebarViewController.TabType(4, "skipIntro", .sf("forward.end.fill")!)
}


class QuickSettingViewController: SidebarViewController {
  override var sidebarType: SidebarController.ViewType {
    .settings
  }
  override var leadingPrefKey: Preference.Key {
    .sidebarSettingsDisplayAtLeading
  }

  override var allTabs: [TabType] {
    [.layout, .video, .audio, .sub, .skipIntro]
  }

  /// Cleedek: reopen the tab that was used last, falling back to Subtitles.
  override var defaultTab: TabType {
    Preference.string(for: .lastQuickSettingTab).flatMap(findTab(named:)) ?? .sub
  }

  override func switchToTab(_ tab: TabType) {
    super.switchToTab(tab)
    Preference.set(tab.name, for: .lastQuickSettingTab)
  }

  override func getTabView(for tab: SidebarViewController.TabType) -> SidebarPane {
    return switch tab {
    case .layout: SidebarLayoutPane(player: player)
    case .video: SidebarVideoPane(player: player)
    case .audio: SidebarAudioPane(player: player)
    case .sub: SidebarSubtitlesPane(player: player)
    case .skipIntro: SidebarSkipIntroPane(player: player)
    default: fatalError()
    }
  }
}

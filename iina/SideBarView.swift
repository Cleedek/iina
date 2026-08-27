//
//  SidebarView.swift
//  iina
//
//  Created by Hechen Li on 2026-05-27.
//  Copyright © 2026 lhc. All rights reserved.
//

class SideBarView: TranslucentView {
  weak var mainWindow: MainWindowController!

  init(mainWindow: MainWindowController) {
    self.mainWindow = mainWindow

    let initialCornerRadius = LayoutValue.panelCornerRadius.get()
    super.init(
      liquidGlassCornerRadius: initialCornerRadius,
      vevCornerRadius: initialCornerRadius,
      padding: (0, 0)
    )

    LayoutValue.panelCornerRadius.use { [weak self] value in
      self?.setCornerRadius(liquidGlass: value, vev: value)
    }
  }

  @MainActor required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}

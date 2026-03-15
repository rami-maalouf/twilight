//
//  TwilightWidgetBundle.swift
//  TwilightWidget
//
//  Created by Ali Waseem on 2025-03-11.
//

import SwiftUI
import WidgetKit

@main
struct TwilightWidgetBundle: WidgetBundle {
  var body: some Widget {
    ProfileControlWidget()
    TwilightWidgetLiveActivity()
    if #available(iOS 18.0, *) {
      SleepModeControlWidget()
    }
  }
}

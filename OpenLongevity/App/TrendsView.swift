import Presentation
import SwiftUI

struct TrendsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Screen(model.tr ? "Eğilimler" : "Trends") {
            if let page = model.board?.trends {
                Caption(text: model.tr ? "Birlikte görülenler" : "Seen together")
                ForEach(page.habits, id: \.name) { habit in
                    Card {
                        Text(habit.name).font(.headline).foregroundStyle(Theme.label)
                        if habit.findings.isEmpty {
                            Text(habit.pending ?? "").font(.footnote).foregroundStyle(Theme.secondary)
                        } else {
                            ForEach(habit.findings, id: \.self) { finding in
                                Text(finding)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.soft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Text(page.note).font(.footnote).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
    }
}

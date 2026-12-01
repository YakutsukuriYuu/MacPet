import AppKit
import Combine
import SwiftUI

final class ShopModel: ObservableObject {
    let economy: EconomyStore
    @Published private(set) var petName: String
    @Published private(set) var message = ""
    private let currentPetName: () -> String
    private let feedFood: (FoodProduct) -> Bool

    init(brain: PetBrain, economy: EconomyStore) {
        self.economy = economy
        petName = brain.petName
        currentPetName = { brain.petName }
        feedFood = { brain.feedFood($0) }
    }

    // Allows transaction ordering to be checked without opening an AppKit window.
    init(economy: EconomyStore, petName: @escaping () -> String,
         feedFood: @escaping (FoodProduct) -> Bool) {
        self.economy = economy
        self.petName = petName()
        currentPetName = petName
        self.feedFood = feedFood
    }

    func refresh() {
        petName = currentPetName()
        message = ""
    }

    func purchase(_ product: FoodProduct) {
        guard economy.coins >= product.price else {
            message = "余额不足：\(product.name)需要 \(product.price) 金币，先去游戏赚金币吧。"
            return
        }
        guard economy.purchase(product) else {
            message = "暂时无法购买，库存已达上限。"
            return
        }
        message = "购买成功：\(product.name) × 1，花费 \(product.price) 金币。"
    }

    func feed(_ product: FoodProduct) {
        guard economy.count(product) > 0 else {
            message = "没有\(product.name)库存，请先购买。"
            return
        }
        guard feedFood(product) else {
            message = "宠物正忙，游戏、拖动或下落结束后再喂食；本次未扣库存。"
            return
        }
        guard economy.consume(product) else {
            message = "库存发生变化，请稍后重试。"
            return
        }
        petName = currentPetName()
        message = "喂食成功：\(petName)吃掉了 1 份\(product.name)。"
    }
}

struct ShopView: View {
    @ObservedObject var model: ShopModel
    @ObservedObject var economy: EconomyStore

    init(model: ShopModel) {
        self.model = model
        economy = model.economy
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("给陪伴加点美味").font(.title2.weight(.semibold))
                        Text("当前角色：\(model.petName)")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Label("\(economy.coins)", systemImage: "circle.grid.2x2.fill")
                            .font(.title2.weight(.semibold)).monospacedDigit()
                        Text("共享金币").font(.caption).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(Color.accentColor)
                }

                if economy.coins == 0 {
                    Label("钱包还是空的，去玩一局接零食赚金币吧。", systemImage: "gamecontroller")
                        .font(.callout)
                }

                ForEach(FoodProduct.allCases) { product in
                    productCard(product)
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("交易消息", systemImage: "info.circle").font(.headline)
                        Text(model.message.isEmpty ? "购买后存入共享背包；喂食成功才消耗库存。" : model.message)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }
                .accessibilityElement(children: .combine)

                VStack(alignment: .leading, spacing: 5) {
                    Text("游戏赚币规则").font(.headline)
                    Text("完整玩完 40 秒，每 10 分兑换 1 金币，不足 10 分的部分舍去。提前结束没有奖励，每局只结算一次。")
                    Text("金币与食物由所有角色共享，关闭说话也能在这里确认交易。")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(Color(red: 0.66, green: 0.35, blue: 0.17))
        .frame(minWidth: 460, minHeight: 560)
    }

    private func productCard(_ product: FoodProduct) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: product.symbol)
                        .font(.system(size: 27))
                        .foregroundStyle(Color(red: 0.66, green: 0.35, blue: 0.17))
                        .frame(width: 44, height: 44)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(product.name).font(.headline)
                        Text(product.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                HStack {
                    Text("\(product.price) 金币 / 份")
                    Spacer()
                    Text("库存 \(economy.count(product))")
                        .monospacedDigit()
                }
                .font(.callout)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Button("购买 1 份") { model.purchase(product) }
                            .disabled(economy.coins < product.price || economy.count(product) == Int.max)
                        Text(economy.count(product) == Int.max ? "库存已达上限" :
                             economy.coins < product.price ? "余额不足，还差 \(product.price - economy.coins) 金币" : "扣除 \(product.price) 金币")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Button("喂食 1 份") { model.feed(product) }
                            .disabled(economy.count(product) == 0)
                        Text(economy.count(product) == 0 ? "暂无库存，请先购买" : "喂给当前角色")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding(8)
        }
    }
}

final class ShopWindowController: NSWindowController {
    private let model: ShopModel

    init(brain: PetBrain, economy: EconomyStore) {
        model = ShopModel(brain: brain, economy: economy)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 690),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "食物商店"
        window.minSize = NSSize(width: 460, height: 560)
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        let hosting = NSHostingView(rootView: ShopView(model: model))
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.orderOut(nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        model.refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refresh() { model.refresh() }
}

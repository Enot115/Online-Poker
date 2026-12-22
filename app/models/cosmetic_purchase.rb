class CosmeticPurchase < ApplicationRecord
  belongs_to :user

  Item = Data.define(:sku, :slot, :name, :price)
  CATALOG = [
    Item.new("classic", :deck_style, "Классика", 0),
    Item.new("cherry", :deck_style, "Вишнёвый сад", 1_500),
    Item.new("polar", :deck_style, "Полярный лёд", 3_000),
    Item.new("orbit", :deck_style, "Орбита", 5_000),
    Item.new("royal", :deck_style, "Чёрное золото", 8_000),
    Item.new("emerald", :felt_style, "Изумруд", 0),
    Item.new("wine", :felt_style, "Бордо", 2_000),
    Item.new("lagoon", :felt_style, "Лагуна", 3_500),
    Item.new("eclipse", :felt_style, "Затмение", 6_000),
    Item.new("noir", :felt_style, "Монте-Карло", 10_000)
  ].index_by(&:sku).freeze

  def self.apply!(user, item, purchase: false)
    user.with_lock do
      if item.price.positive? && !user.cosmetic_purchases.exists?(sku: item.sku)
        next :locked unless purchase
        raise User::InsufficientChipsError if user.chip_balance < item.price
        user.cosmetic_purchases.create!(sku: item.sku, price: item.price)
        user.chip_balance -= item.price
        bought = true
      end
      user.update!(item.slot => item.sku)
      bought ? :bought : :equipped
    end
  end
end

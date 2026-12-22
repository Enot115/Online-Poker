class ShopController < ApplicationController
  before_action :require_login, only: :apply

  def index
    @owned = current_user ? current_user.cosmetic_purchases.pluck(:sku) : []
  end

  def apply
    item = CosmeticPurchase::CATALOG[params[:sku]]
    return head :not_found unless item
    operation = params[:operation]
    return head :unprocessable_entity unless %w[buy equip].include?(operation)

    result = CosmeticPurchase.apply!(current_user, item, purchase: operation == "buy")
    target = shop_path(anchor: "group-#{item.slot}")
    if result == :locked
      redirect_to target, status: :see_other, alert: "Сначала купите это оформление."
    else
      message = result == :bought ? "Куплено за #{item.price} фишек и применено" : "Применено"
      redirect_to target, status: :see_other, notice: "#{message} · #{item.name}"
    end
  rescue User::InsufficientChipsError
    redirect_to shop_path, status: :see_other, alert: "Не хватает фишек. Баланс не изменился."
  end
end

require "test_helper"

class ShopTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Игрок", email: "shop@example.org", password: "example-123", chip_balance: 10_000)
  end

  def login
    post login_path, params: { email: @user.email, password: "example-123" }
  end

  test "guests can preview every style but cannot buy" do
    get shop_path
    assert_select ".swatch", count: 10
    assert_select "#fitting"
    post shop_item_path("royal"), params: { operation: "buy" }
    assert_redirected_to login_path
    assert_empty CosmeticPurchase.all
  end

  test "use the catalog price exactly once and keep both choices after login" do
    login
    2.times { post shop_item_path("royal"), params: { operation: "buy", price: 1 } }
    assert_equal 2_000, @user.reload.chip_balance
    assert_equal 8_000, @user.cosmetic_purchases.sole.price
    post shop_item_path("wine"), params: { operation: "buy" }
    assert_equal 0, @user.reload.chip_balance
    post shop_item_path("classic"), params: { operation: "equip" }
    assert_equal "classic", @user.reload.deck_style
    post shop_item_path("royal"), params: { operation: "equip" }
    login
    table = PokerTable.create!(name: "Club", small_blind: 5, big_blind: 10, buy_in: 100)
    get table_path(table)
    assert_select "#game-view[data-deck=royal][data-felt=wine]"
    get shop_path
    assert_select ".chosen", count: 2
    assert_equal 2, CosmeticPurchase.count
    guest = open_session
    guest.get table_path(table)
    assert_includes guest.response.body, 'data-deck="classic" data-felt="emerald"'
  end

  test "unknown items, locked styles and insufficient funds leave the account intact" do
    login
    post shop_item_path("missing"), params: { operation: "buy" }
    assert_response :not_found
    post shop_item_path("royal"), params: { operation: "equip" }
    assert_equal "classic", @user.reload.deck_style
    @user.debit_chips!(9_999)
    post shop_item_path("wine"), params: { operation: "buy" }
    assert_equal 1, @user.reload.chip_balance
    assert_equal "emerald", @user.felt_style
    assert_empty @user.cosmetic_purchases
  end

  test "only an administrator can enable an external HTTPS donation page or disable it" do
    login
    url = "https://example.org/club"
    get root_path
    assert_select "#support-dialog"
    patch admin_support_path, params: {settings: { support_url: url }}
    assert_response :forbidden
    @user.update!(club_admin: true)
    patch admin_support_path, params: {settings: { support_url: url }}
    assert_equal url, ClubSetting.support_url
    ["javascript:alert(1)", "http://example.org", "https://name:password@example.org"].each do |unsafe|
      patch admin_support_path, params: {settings: {support_url: unsafe}}
      assert_equal url, ClubSetting.support_url
    end
    [root_path,shop_path].each do |path|
      get path
      assert_select "a.support-action[href=?][target=_blank]", url
      assert_select "#support-dialog", count: 0
    end
    patch admin_support_path, params: {settings: {support_url: ""}}
    assert_nil ClubSetting.support_url
    assert_equal 10_000, @user.reload.chip_balance
  end
end

require "test_helper"

class HandLabelTest < ActiveSupport::TestCase
  test "only the made combination is highlighted, without kickers" do
    [
      [%w[AS KC], 0, %w[AS]],
      [%w[JS JD], 1, %w[JS JD]],
      [%w[AS AC 3C 3D 8H 8C KD], 2, %w[AS AC 8H 8C]],
      [%w[QS QC QH TD 8S], 3, %w[QS QC QH]],
      [%w[AS 2C 3D 4H 5D 6S KC], 4, %w[2C 3D 4H 5D 6S]],
      [%w[AS 3S 5S JS 9S 8S 2C], 5, %w[AS 5S JS 9S 8S]],
      [%w[AS AC AH KC KD KH 2S], 6, %w[AS AC AH KC KD]],
      [%w[5S 5D 5C 5H AS], 7, %w[5S 5D 5C 5H]],
      [%w[AS 2S 3S 4S 5S QH KH], 8, %w[AS 2S 3S 4S 5S]],
      [%w[AS KS QS JS TS 5D 4C], 9, %w[AS KS QS JS TS]]
    ].each do |cards, expected, highlights|
      rank, selected = HandLabel.best(cards)
      assert_equal expected, rank
      assert_equal highlights.sort, selected.sort
    end
  end
end

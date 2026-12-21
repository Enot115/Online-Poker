class HandLabel
  NAMES = ["Старшая карта", "Пара", "Две пары", "Сет / тройка", "Стрит", "Флеш",
           "Фулл-хаус", "Каре", "Стрит-флеш", "Роял-флеш"].freeze

  def self.index(cards)
    return if cards.empty?
    cards.combination([cards.size, 5].min).map do |combo|
      values = combo.map { |c| TexasHoldem::RANKS.index(c[0]) + 2 }.sort
      groups = values.tally.values.sort.reverse
      flush = combo.size == 5 && combo.map(&:last).uniq.one?
      straight = values.uniq.size == 5 && (values.last - values.first == 4 || values == [2,3,4,5,14])
      next 9 if straight && flush && values.first == 10
      next 8 if straight && flush
      next 7 if groups.first == 4
      next 6 if groups == [3,2]
      next 5 if flush
      next 4 if straight
      next 3 if groups.first == 3
      next 2 if groups.take(2) == [2,2]
      groups.first == 2 ? 1 : 0
    end.max
  end
end

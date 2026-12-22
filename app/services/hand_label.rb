class HandLabel
  NAMES = ["Старшая карта", "Пара", "Две пары", "Сет / тройка", "Стрит", "Флеш",
           "Фулл-хаус", "Каре", "Стрит-флеш", "Роял-флеш"].freeze

  def self.index(cards)
    best(cards).first
  end

  # Compare ranks first, then the actual values within each rank. Kickers
  # break ties but are not part of the highlighted pair, trips or quads.
  def self.best(cards)
    return [nil, []] if cards.empty?

    score, selected = cards.combination([cards.size, 5].min).map do |combo|
      groups = combo.group_by { |card| TexasHoldem::RANKS.index(card[0]) + 2 }
      ordered = groups.keys.sort_by { |value| [-groups[value].size, -value] }
      counts = ordered.map { |value| groups[value].size }
      flush = combo.size == 5 && combo.map(&:last).uniq.one?
      wheel = ordered == [14, 5, 4, 3, 2]
      straight = ordered.size == 5 && (wheel || ordered.first - ordered.last == 4)
      rank = if straight && flush
        ordered.last == 10 ? 9 : 8
      elsif counts.first == 4 then 7
      elsif counts == [3, 2] then 6
      elsif flush then 5
      elsif straight then 4
      elsif counts.first == 3 then 3
      elsif counts.take(2) == [2, 2] then 2
      elsif counts.first == 2 then 1
      else 0
      end
      highlighted = case rank
      when 0 then groups.fetch(ordered.first)
      when 1, 2, 3, 7 then groups.values.select { |group| group.size > 1 }.flatten
      else combo
      end
      [[rank, wheel ? [5] : ordered], highlighted]
    end.max_by(&:first)
    [score.first, selected]
  end
end

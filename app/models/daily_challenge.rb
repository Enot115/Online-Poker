class DailyChallenge < ApplicationRecord
  has_many :challenge_completions, dependent: :destroy
  has_many :completing_users, through: :challenge_completions, source: :user

  validates :title, :prompt, :answer, :active_on, presence: true
  validates :hour, numericality: { only_integer: true, in: 0..23 }, allow_nil: true
  validates :reward_chips, numericality: { only_integer: true, greater_than: 0 }

  REWARDS = { 1 => [150, 200, 250], 2 => [350, 425, 500], 0 => [750, 875, 1000] }.freeze
  attr_reader :revision

  def self.tasks(user)
    REWARDS.keys.map { |tier| next_task(user, tier) }
  end

  # Only solved tasks are persisted. A reload or another tab gets the same
  # problem until the player's last completion for this tier changes.
  def self.next_task(user, tier)
    previous = user.completed_challenges.where(tier: tier).order("daily_challenges.id DESC").first if user
    new(tier: tier, active_on: Date.current).generate(user, previous)
  end

  def generate(user, previous)
    @revision = "#{tier}-#{user&.id}-#{previous&.id || 0}"
    random = Random.new(Digest::SHA256.hexdigest("#{Rails.application.secret_key_base}/#{revision}").to_i(16))
    self.reward_chips = (REWARDS.fetch(tier) - [previous&.reward_chips]).sample(random: random)
    last_prompt = previous&.prompt
    loop do
      a = random.rand(3..30)
      b = random.rand(2..12)
      c = random.rand(2..9)
      alternate = random.rand(2).zero?
      self.title, self.prompt, self.answer = case tier
      when 1
        if alternate
          ["Разминка", "(#{a} + #{b}) × #{c}", (a + b) * c]
        else
          ["Разминка", "#{a} + #{b} × #{c}", a + b * c]
        end
      when 2
        if alternate
          ["Уравнение", "#{c}(x + #{b}) = #{c * (a + b)}", a]
        else
          ["Уравнение", "#{c}x + #{b} = #{c * a + b}", a]
        end
      when 0
        power = random.rand(2..5)
        exponent = "⁰¹²³⁴⁵"[power]
        term = alternate ? "#{b}" : "#{2 * b}x"
        ["Определённый интеграл", "∫₀¹ (#{a * (power + 1)}x#{exponent} + #{term}) dx", a + b]
      end
      break if prompt != last_prompt
    end
    self
  end

  def self.submit(user:, revision:, answer:)
    tier = REWARDS.keys.find { |key| revision.to_s.start_with?("#{key}-") }
    return :stale unless tier

    user.with_lock do
      task = next_task(user, tier)
      next :stale unless task.revision == revision
      next :incorrect unless task.answer == answer.to_s.strip

      task.save!
      task.challenge_completions.create!(user:, reward_chips: task.reward_chips)
      user.credit_chips!(task.reward_chips)
      task.reward_chips
    end
  end
end

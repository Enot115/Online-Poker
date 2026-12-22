require "test_helper"

class DailyChallengeTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(name: "Игрок", email: "player@example.com", password: "secure-pass-123")
  end

  test "all levels can be solved repeatedly without waiting or paying twice" do
    total = 0
    5.times do
      DailyChallenge.tasks(@user).each do |task|
        result = DailyChallenge.submit(user: @user, revision: task.revision, answer: task.answer)
        assert_equal task.reward_chips, result
        total += result
        assert_equal :stale, DailyChallenge.submit(user: @user, revision: task.revision, answer: task.answer)
        replacement = DailyChallenge.next_task(@user, task.tier)
        assert_not_equal task.prompt, replacement.prompt
        assert_not_equal task.reward_chips, replacement.reward_chips
        assert_equal total, @user.reload.chip_balance
      end
    end
    assert_equal 15, @user.challenge_completions.count
  end

  test "a solution replaces only its own level and cannot be replayed by another user" do
    other = User.create!(name: "Друг", email: "other@example.com", password: "secure-pass-123")
    first, *rest = DailyChallenge.tasks(@user)
    assert_equal :stale, DailyChallenge.submit(user: other, revision: first.revision, answer: first.answer)
    assert_equal 0, other.reload.chip_balance
    assert_equal first.reward_chips, DailyChallenge.submit(user: @user, revision: first.revision, answer: first.answer)
    assert_equal rest.map(&:revision), DailyChallenge.tasks(@user).drop(1).map(&:revision)
  end

  test "wrong answers and hour changes preserve every task and reward" do
    tasks = DailyChallenge.tasks(@user)
    assert_equal :incorrect, DailyChallenge.submit(user: @user, revision: tasks.last.revision, answer: "-1")
    assert_equal 0, @user.reload.chip_balance
    assert_empty @user.challenge_completions
    travel 2.hours do
      assert_equal tasks.map(&:prompt), DailyChallenge.tasks(@user).map(&:prompt)
      assert_equal tasks.map(&:reward_chips), DailyChallenge.tasks(@user).map(&:reward_chips)
    end
  end
end

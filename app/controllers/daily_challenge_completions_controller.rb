class DailyChallengeCompletionsController < ApplicationController
  before_action :require_login

  def create
    result = DailyChallenge.submit(user: current_user, revision: params[:challenge_id], answer: params[:answer])
    case result
    when :stale
      redirect_to earn_chips_path, alert: "Эта задача уже сменилась. Решите новый пример."
    when :incorrect
      redirect_to earn_chips_path, alert: "Ответ неверный. Попробуйте ещё раз."
    else
      redirect_to earn_chips_path, notice: "Верно! На баланс начислено #{result} фишек."
    end
  end
end

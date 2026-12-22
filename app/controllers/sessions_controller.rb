class SessionsController < ApplicationController
  def new
    redirect_to root_path if logged_in?
  end

  def create
    user = User.find_by(email: params[:email].to_s.strip.downcase)

    if user&.authenticate(params[:password])
      return redirect_to login_path, alert: "Аккаунт заблокирован." if user.blocked?
      redirect_to sign_in_player(user), notice: "Вы вошли в аккаунт."
    else
      flash.now[:alert] = "Неверный email или пароль."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    user = current_user
    user&.table_seats&.active&.includes(:poker_table)&.each { |seat| seat.poker_table.release_seat!(seat.id) }
    reset_session
    ActionCable.server.remote_connections.where(current_user: user).disconnect if user
    redirect_to root_path, notice: "Вы вышли из аккаунта."
  end
end

class ApplicationController < ActionController::Base
  helper_method :current_user, :logged_in?

  private

  def require_login
    return if logged_in?

    redirect_to login_path, alert: "Войдите в аккаунт, чтобы продолжить."
  end

  def current_user
    @current_user ||= User.find_by(id: session[:user_id], blocked: false)
  end

  def sign_in_player(user)
    link = session[:pending_room]
    reset_session
    session[:user_id] = user.id
    link ? room_link_path(link["id"], link["token"]) : root_path
  end

  def logged_in?
    current_user.present?
  end
end

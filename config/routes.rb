Rails.application.routes.draw do
  get "/friends", to: "club#index", as: :club
  post "/friends/:id/request", to: "club#request_friend", as: :friend_request
  post "/requests/:id/answer", to: "club#answer", as: :friend_answer
  post "/rooms", to: "club#create_table", as: :create_room
  post "/rooms/:id/close", to: "club#close", as: :close_room
  post "/rooms/:id/invite", to: "club#invite", as: :invite
  post "/tables/:id/chat", to: "poker_tables#chat", as: :chat
  post "/tables/:id/resume", to: "poker_tables#resume", as: :resume_table
  patch "/rooms/:id", to: "club#settings", as: :room_settings
  post "/rooms/:id/rotate", to: "club#rotate", as: :rotate_room
  get "/join/:id/:token", to: "room_links#show", as: :room_link
  post "/join/:id/:token", to: "room_links#accept"
  get "/admin", to: "admin#index", as: :admin
  post "/admin/users/:id", to: "admin#player", as: :admin_player
  post "/admin/tables/:id", to: "admin#table", as: :admin_table
  get "/shop", to: "shop#index", as: :shop
  post "/shop/:sku", to: "shop#apply", as: :shop_item
  patch "/admin/support", to: "admin#support", as: :admin_support
  root "home#show"
  get "/up", to: "rails/health#show", as: :rails_health_check
  mount ActionCable.server => "/cable"

  get "/registration", to: "users#new", as: :registration
  post "/registration", to: "users#create"
  
  get "/login", to: "sessions#new", as: :login
  post "/login", to: "sessions#create"
  delete "/logout", to: "sessions#destroy", as: :logout
  
  get "/tables/:id", to: "pages#table", as: :table
  post "/tables/:id/join", to: "poker_tables#join", as: :join_table
  post "/tables/:id/rebuy", to: "poker_tables#rebuy", as: :rebuy_table
  post "/tables/:id/heartbeat", to: "poker_tables#heartbeat", as: :seat_heartbeat
  delete "/tables/:id/leave", to: "poker_tables#leave", as: :leave_table
  post "/tables/:id/actions", to: "poker_tables#action", as: :table_action
  post "/tables/:id/next-hand", to: "poker_tables#next_hand", as: :next_hand
  get "/earn", to: "pages#earn", as: :earn_chips
  post "/daily-challenge/solve", to: "daily_challenge_completions#create", as: :solve_daily_challenge
  get "/profile", to: "pages#profile", as: :profile
end

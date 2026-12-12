Rails.application.routes.draw do
  # devise_for :users
  # devise_for :users, controllers: {
  #   registrations: 'users/registrations',
  #   sessions: 'users/sessions'
  # }

  # config/routes.rb
  devise_for :users,
    controllers: {
      registrations: 'users/registrations',
      sessions: 'users/sessions',

      
    }




  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  devise_scope :user do
    patch '/users/change_password', to: 'users/registrations#change_password'
  end
  # Defines the root path route ("/")
  # root "posts#index"
  namespace :api do
    namespace :v1 do
      post "users/forgot_password", to: "users#forgot_password"
      post "users/reset_password", to: "users#reset_password"
      post "users/change_password", to: "users#change_password"
      # resources :payment_details, only: [:create, :index, :show]
      # resource :certificate, only: [:show]
      # resources :certificates, only: [:show]
      # resources :certificates, only: [:show], defaults: { format: :pdf }
      resources :certificates, only: [:show]
      # get "/test_pdf", to: "certificates#test_pdf"
      # get "certificate/:id", to: "certificates#test_pdf"
      get 'certificate/:id', to: 'certificates#test_pdf', defaults: { format: :pdf }
      get '/show_details', to: 'certificates#show_details'
      get '/user_details', to: 'certificates#user_details'
      resources :transactions, only: [:show]
      post "transactions/:id/next_page", to: "transactions#create_next_page"
      post "upload_transactions/:id", to: "transactions#upload"
      get 'profile', to: 'profiles#show'
      patch 'profile', to: 'profiles#update'

      post 'change_trader_fee', to: 'profiles#change_the_fees'

      get 'get_change_trader_fee', to: 'profiles#get_change_trader_fee'

      post 'get_change_trader_fee_admin', to: 'profiles#get_change_trader_fee_admin'

      post 'change_trader_min' , to: 'profiles#change_trader_min'

      post 'change_trader_max' , to: 'profiles#change_trader_max'
      
      # resources :contributions, only: [:index, :create]

      resources :contributions, only: [:index, :create] do
        member do
          put :approve
          put :reject
        end
      end
      


      resources :notifications, only: [:index, :create] do
        member do
          patch :read, to: 'notifications#mark_as_read'
        end
      end

      resources :admin_notifications, only: [:index] do
        member do
          patch :read, to: 'admin_notifications#mark_as_read'
          patch :update_payout_day, to: 'admin_notifications#upcoming_payouts'
          patch :update_contribution_amount 
        end
      end

    end
  end
  namespace :api do
    namespace :v1 do
      delete '/users/:id', to: 'users#destroy'
    end
  end
end

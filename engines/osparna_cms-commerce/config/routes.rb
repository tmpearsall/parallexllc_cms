# frozen_string_literal: true

OsparnaCms::Commerce::Engine.routes.draw do
  resources :products, only: %i[index show]
  resource :cart, only: %i[show]
  resources :cart_items, only: %i[create update destroy]
  resource :checkout, only: %i[create]
  post "webhooks/stripe", to: "webhooks#stripe"
  get "checkout/success", to: "checkouts#success", as: :checkout_success

  # The shop owner's screens. Every controller in here sits behind the auth engine's login.
  namespace :admin do
    resources :products, except: %i[show destroy] do
      resources :variants, only: %i[create update destroy]
      resources :photos, only: :destroy
    end
    resources :orders, only: %i[index show update]
  end

  root to: "products#index"
end

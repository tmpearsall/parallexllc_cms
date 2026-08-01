# frozen_string_literal: true

OsparnaCms::Commerce::Engine.routes.draw do
  resources :products, only: %i[index show]
  resource :cart, only: %i[show]
  resources :cart_items, only: %i[create update destroy]
  resource :checkout, only: %i[create]
  post "webhooks/stripe", to: "webhooks#stripe"
  get "checkout/success", to: "checkouts#success", as: :checkout_success

  root to: "products#index"
end

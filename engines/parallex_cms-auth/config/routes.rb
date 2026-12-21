# frozen_string_literal: true

ParallexCms::Auth::Engine.routes.draw do
  resource :session, only: %i[new create destroy]
  resources :passwords, param: :token, only: %i[new create edit update]

  root to: "sessions#new"
end

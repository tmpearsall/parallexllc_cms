# frozen_string_literal: true

ParallexCms::Booking::Engine.routes.draw do
  resources :services, only: %i[index]
  get "availabilities", to: "availabilities#index"
  resources :appointments, only: %i[new create]
  root to: "appointments#new"
end

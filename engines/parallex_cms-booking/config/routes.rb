# frozen_string_literal: true

ParallexCms::Booking::Engine.routes.draw do
  # "Request a visit": the customer leaves a phone number and the owner calls back to agree a time.
  get "visit", to: "visit_requests#new", as: :visit
  post "visit", to: "visit_requests#create"
  get "visit/thanks", to: "visit_requests#thanks", as: :visit_thanks

  namespace :admin do
    resources :visit_requests, only: %i[index show update]
  end

  # Exact time slots, for a shop that wants to book the calendar itself (BOOKING_MODE=slots).
  resources :services, only: %i[index]
  get "availabilities", to: "availabilities#index"
  resources :appointments, only: %i[new create]

  root to: ParallexCms::Booking.mode == "slots" ? "appointments#new" : "visit_requests#new"
end

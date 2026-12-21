# frozen_string_literal: true

OsparnaCms::Pages::Engine.routes.draw do
  root to: "pages#home"

  # The owner's screens. Every controller in here sits behind the site operator's login.
  scope path: "manage", module: :admin, as: :admin do
    resources :pages, except: :show do
      member do
        patch :publish
        patch :unpublish
      end
    end
    resource :settings, only: %i[show update]
  end

  # Last on purpose: any other address is a page, "about" or "about/team".
  get "*path", to: "pages#show", as: :page, format: false
end

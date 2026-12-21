# frozen_string_literal: true

ParallexCms::Posts::Engine.routes.draw do
  root to: "posts#index"
  get "feed", to: "posts#feed", defaults: { format: "atom" }, as: :feed

  # The editing screens. Every controller in here sits behind the site operator's login.
  namespace :admin do
    resource :wordpress_import, only: %i[new create] do
      post :preview
    end
    resources :ideas, only: %i[index create update destroy] do
      post :draft, on: :member
      post :suggest, on: :collection
    end
    resource :settings, only: %i[show update]
    resources :posts, except: :show do
      member do
        patch :publish
        patch :unpublish
      end
    end
  end

  # Last on purpose: a catch-all for /blog/<slug>. Post#slug refuses "admin" and "feed".
  get ":slug", to: "posts#show", as: :post
end

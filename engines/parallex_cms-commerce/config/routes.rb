# frozen_string_literal: true

ParallexCms::Commerce::Engine.routes.draw do
  resources :products, only: %i[index show] do
    resources :reviews, only: :create
  end
  get "downloads/:token", to: "downloads#show", as: :downloads
  get "downloads/:token/:product_id", to: "downloads#file", as: :download_file
  resource :cart, only: %i[show update]
  # The shop's return rules, in the owner's words.
  get "returns", to: "returns#show", as: :returns
  resources :cart_items, only: %i[create update destroy]
  resource :checkout, only: %i[create]
  # Where PayPal sends the buyer back after they approve a payment (it is started from the cart's checkout form).
  get "checkout/paypal/return", to: "checkouts#paypal_return", as: :paypal_return
  # Shopper accounts (needs the customer_accounts generator; a 404 otherwise).
  resource :account, only: %i[show update]
  post "webhooks/stripe", to: "webhooks#stripe"
  post "webhooks/paypal", to: "webhooks#paypal"
  get "checkout/success", to: "checkouts#success", as: :checkout_success

  # "Request a quote" for custom and bulk jobs: no cart, no payment.
  get "quote", to: "quote_requests#new", as: :quote
  post "quote", to: "quote_requests#create"
  get "quote/thanks", to: "quote_requests#thanks", as: :quote_thanks

  # JSON for outside services (a shipping tool, say), behind an API key. See the README.
  namespace :api do
    namespace :v1 do
      resources :orders, only: %i[index show] do
        post :tracking, on: :member
      end
    end
  end

  # The shop owner's screens. Every controller in here sits behind the auth engine's login.
  namespace :admin do
    resources :products, except: %i[show destroy] do
      resources :variants, only: %i[create update destroy]
      resources :photos, only: :destroy
    end
    resources :orders, only: %i[index show update] do
      resources :refunds, only: :create
      resource :receipt, only: :show do
        post :email
      end
    end
    resources :quote_requests, only: %i[index show update]
    resources :shipping_zones, except: :show do
      patch :free, on: :collection
      resources :shipping_rates, only: %i[create update destroy]
    end
    resource :pirate_ship, only: :show, controller: "pirate_ship" do
      get :export
      post :preview
      post :apply
    end
    resources :reviews, only: %i[index update destroy]
    resources :package_profiles, except: :show
    resources :tax_rates, except: :show
    resources :return_rules, except: :show
    resources :palette_colors, except: :show
    resource :color_map, only: %i[show update]
    resources :material_joins, only: %i[create destroy]
    resource :palette_import, only: %i[new create] do
      get :export
      get :sample
      post :preview
    end
    resources :coupons, except: :show
    resources :api_keys, only: %i[index new create destroy]
    resources :abandoned_carts, only: %i[index update]
    resources :supplier_orders, only: %i[index update]
    resource :catalog_import, only: %i[new create] do
      get :template
      post :preview
    end
    resources :phone_orders, only: %i[new create]
    resource :settings, only: %i[show update] do
      post :test_email
    end
  end

  root to: "products#index"
end

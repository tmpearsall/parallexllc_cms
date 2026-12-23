# frozen_string_literal: true

ParallexCms::Pages::Engine.routes.draw do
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
    resource :business, only: %i[show update], controller: "business"
    resource :identity, only: %i[show update], controller: "identity"
    resources :redirects, except: :show
    resources :media, only: %i[index create update destroy]
  end

  get "sitemap.xml", to: "sitemaps#show", defaults: { format: "xml" }, as: :sitemap
  get "robots.txt", to: "sitemaps#robots", defaults: { format: "text" }, as: :robots

  # Last on purpose: any other address is a page, "about" or "about/team".
  # Rails' own addresses (/rails/active_storage/... pictures) are not pages: see ReservedPaths.
  get "*path", to: "pages#show", as: :page, format: false, constraints: ParallexCms::Pages::ReservedPaths.page_address
end

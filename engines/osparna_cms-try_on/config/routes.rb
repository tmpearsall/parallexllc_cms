# frozen_string_literal: true

OsparnaCms::TryOn::Engine.routes.draw do
  resource :generation, only: %i[new create], controller: "generations"
  root to: "generations#new"
end

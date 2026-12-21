# frozen_string_literal: true

ParallexCms::TryOn::Engine.routes.draw do
  resource :generation, only: %i[new create], controller: "generations"
  root to: "generations#new"
end

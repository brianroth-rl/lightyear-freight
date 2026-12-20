require "sidekiq/web"

Rails.application.routes.draw do
  root "jobs#index"

  resources :customers, only: %i[index show]
  resources :jobs, only: %i[index show] do
    resources :notes, only: :create
  end

  mount Sidekiq::Web => "/sidekiq"
end

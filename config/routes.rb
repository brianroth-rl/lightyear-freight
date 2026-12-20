require "sidekiq/web"

Rails.application.routes.draw do
  root "issues#index"

  resources :issues, only: %i[show update]
  resources :rule_runs, only: :create
  resources :customers, only: %i[index show]
  resources :jobs, only: %i[index show] do
    resources :notes, only: :create
    resources :reviews, only: :create
  end
  resources :reviews, only: :show

  mount Sidekiq::Web => "/sidekiq"
end

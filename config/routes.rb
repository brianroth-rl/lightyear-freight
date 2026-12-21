require "sidekiq/web"
require "sidekiq/cron/web"

Rails.application.routes.draw do
  root "issues#index"

  resources :issues, only: %i[show update]
  resources :rule_runs, only: :create
  resources :customers, only: %i[index show] do
    get :pricing, to: "pricing#show"
  end
  resources :pilots, only: %i[index show]
  resources :destinations, only: %i[index show] do
    resources :tariffs, only: %i[create edit update destroy]
  end
  get :pricing, to: "pricing#index"
  resources :label_runs, only: :create
  resources :bookings, only: %i[create show update destroy] do
    resource :chat, only: %i[show create update], controller: "booking_chats"
  end
  resources :jobs, only: %i[index show] do
    resources :notes, only: :create
    resource :pilot, only: %i[edit update], controller: "job_pilots"
    resources :charges, only: :create, controller: "job_charges"
    resources :steps, only: %i[new create], controller: "job_steps"
    resources :reviews, only: :create
  end
  resources :reviews, only: :show
  resource :automatic_reviews, only: %i[show update]
  resources :invoices, only: %i[show update] do
    resources :lines, only: :create, controller: "invoice_lines"
  end
  resources :payment_reminders, only: %i[index show update]

  mount Sidekiq::Web => "/sidekiq"
end

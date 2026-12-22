require "sidekiq/web"
require "sidekiq/cron/web"

Rails.application.routes.draw do
  root "issues#index"

  resources :issues, only: %i[show update]
  resources :rule_runs, only: :create
  resource :simulation, only: :update
  resources :accounts, only: %i[index show]
  resources :pilots, only: %i[index show]
  resources :destinations, only: %i[index show] do
    resources :system_charges, only: %i[create edit update destroy]
  end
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
  resource :search, only: :show
  resources :invoices, only: %i[index show update] do
    resources :lines, only: :create, controller: "invoice_lines"
  end
  resources :payment_reminders, only: %i[index show update]
  resources :payment_reminder_approvals, only: :create

  mount Sidekiq::Web => "/sidekiq"
end

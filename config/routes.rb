Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      # Events
      resources :events, only: [:index, :show]

      # Ticket types nested under events
      resources :events do
        resources :ticket_types, only: [:index, :show], module: :events
      end

      # Orders
      resources :orders, only: [:create, :show]
    end
  end

  # Health check
  get "/health", to: proc { [200, {}, [{ status: "ok" }.to_json]] }
end

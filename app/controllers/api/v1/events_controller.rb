module Api
  module V1
    class EventsController < ApplicationController
      # GET /api/v1/events
      # Returns upcoming published events with optional filtering
      def index
        events = Event.published.upcoming

        # Optional filter: only events with available tickets
        if params[:available_only].in?(["true", "1"])
          events = events.with_available_tickets
        end

        # Pagination (simple offset-based; replace with cursor for large datasets)
        page     = [params.fetch(:page, 1).to_i, 1].max
        per_page = [[params.fetch(:per_page, 20).to_i, 1].max, 100].min
        events   = events.offset((page - 1) * per_page).limit(per_page)

        render json: {
          data: JSON.parse(EventBlueprint.render(events, view: :with_ticket_types)),
          meta: { page: page, per_page: per_page }
        }
      end

      # GET /api/v1/events/:id
      def show
        event = Event.includes(:ticket_types).find(params[:id])
        render json: { data: JSON.parse(EventBlueprint.render(event, view: :with_ticket_types)) }
      end
    end
  end
end

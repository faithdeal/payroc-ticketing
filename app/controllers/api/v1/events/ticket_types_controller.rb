module Api
  module V1
    module Events
      class TicketTypesController < ApplicationController
        before_action :set_event

        # GET /api/v1/events/:event_id/ticket_types
        def index
          ticket_types = @event.ticket_types.active

          render json: {
            data: JSON.parse(TicketTypeBlueprint.render(ticket_types))
          }
        end

        # GET /api/v1/events/:event_id/ticket_types/:id
        def show
          ticket_type = @event.ticket_types.find(params[:id])
          render json: { data: JSON.parse(TicketTypeBlueprint.render(ticket_type)) }
        end

        private

        def set_event
          @event = Event.find(params[:event_id])
        end
      end
    end
  end
end

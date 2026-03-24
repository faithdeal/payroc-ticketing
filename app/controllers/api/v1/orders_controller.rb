module Api
  module V1
    class OrdersController < ApplicationController
      # POST /api/v1/orders
      #
      # Request body:
      # {
      #   "order": {
      #     "customer_email": "alice@example.com",
      #     "customer_name": "Alice Smith",
      #     "items": [
      #       { "ticket_type_id": 1, "quantity": 2 },
      #       { "ticket_type_id": 3, "quantity": 1 }
      #     ]
      #   }
      # }
      def create
        result = PurchaseOrderService.call(
          customer_email: order_params[:customer_email],
          customer_name:  order_params[:customer_name],
          items:          items_params
        )

        if result.success?
          order = Order.includes(order_items: :ticket_type).find(result.order.id)
          render json: {
            data: JSON.parse(OrderBlueprint.render(order, view: :with_items))
          }, status: :created
        else
          render_errors(result.errors)
        end
      end

      # GET /api/v1/orders/:id
      #
      # Look up by confirmation_number or numeric id.
      # Customers can look up their own order by providing their email as a
      # query param — this is a lightweight guard before auth is added.
      def show
        order = find_order
        render json: {
          data: JSON.parse(OrderBlueprint.render(order, view: :with_items))
        }
      end

      private

      def find_order
        # Support lookup by confirmation_number (e.g. "TKT-ABC12345") or id
        key = params[:id]
        scope = Order.includes(order_items: :ticket_type)

        order = if key =~ /\ATKT-/i
          scope.find_by!(confirmation_number: key.upcase)
        else
          scope.find(key)
        end

        # Optional email guard — soft auth until real auth is added
        if params[:email].present? && order.customer_email != params[:email].downcase.strip
          raise ActiveRecord::RecordNotFound, "Order not found"
        end

        order
      end

      def order_params
        params.require(:order).permit(:customer_email, :customer_name)
      end

      def items_params
        params.require(:order)
              .permit(items: [:ticket_type_id, :quantity])
              .fetch(:items, [])
              .map(&:to_h)
              .map(&:symbolize_keys)
      end
    end
  end
end

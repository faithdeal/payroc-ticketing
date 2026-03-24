require "rails_helper"

RSpec.describe "Orders API", type: :request do
  let(:event) do
    create(:event,
      status:    "published",
      starts_at: 14.days.from_now.change(hour: 19),
      ends_at:   14.days.from_now.change(hour: 22))
  end
  let!(:ga_ticket)  { create(:ticket_type, event: event, name: "GA",  price_cents: 3500, capacity: 100, sold_count: 0) }
  let!(:vip_ticket) { create(:ticket_type, event: event, name: "VIP", price_cents: 12000, capacity: 20, sold_count: 0) }

  # -------------------------------------------------------------------------
  # POST /api/v1/orders
  # -------------------------------------------------------------------------
  describe "POST /api/v1/orders" do
    let(:valid_payload) do
      {
        order: {
          customer_email: "alice@example.com",
          customer_name:  "Alice Smith",
          items: [
            { ticket_type_id: ga_ticket.id,  quantity: 2 },
            { ticket_type_id: vip_ticket.id, quantity: 1 }
          ]
        }
      }
    end

    context "with valid payload" do
      before { post_order(valid_payload) }

      it "returns 201 Created" do
        expect(response).to have_http_status(:created)
      end

      it "returns the order with confirmation number" do
        data = json_response["data"]
        expect(data["confirmation_number"]).to match(/\ATKT-[A-Z0-9]{8}\z/)
        expect(data["customer_email"]).to eq("alice@example.com")
        expect(data["status"]).to eq("confirmed")
      end

      it "returns the correct total" do
        data = json_response["data"]
        expected_total = (ga_ticket.price_cents * 2 + vip_ticket.price_cents) / 100.0
        expect(data["total"].to_f).to eq(expected_total)
      end

      it "returns order items with snapshotted prices" do
        items = json_response["data"]["items"]
        expect(items.length).to eq(2)
        ga_item = items.find { |i| i["ticket_type_id"] == ga_ticket.id }
        expect(ga_item["unit_price_cents"]).to eq(ga_ticket.price_cents)
        expect(ga_item["quantity"]).to eq(2)
      end

      it "decrements available inventory" do
        expect(ga_ticket.reload.sold_count).to eq(2)
        expect(vip_ticket.reload.sold_count).to eq(1)
      end
    end

    context "with invalid payload" do
      it "returns 422 for missing email" do
        post_order(order: valid_payload[:order].merge(customer_email: ""))
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_response["errors"]).to be_present
      end

      it "returns 422 for missing name" do
        post_order(order: valid_payload[:order].merge(customer_name: ""))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 for invalid email" do
        post_order(order: valid_payload[:order].merge(customer_email: "not-email"))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 for empty items" do
        post_order(order: valid_payload[:order].merge(items: []))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 for zero quantity" do
        post_order(order: valid_payload[:order].merge(
          items: [{ ticket_type_id: ga_ticket.id, quantity: 0 }]
        ))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 for non-existent ticket_type_id" do
        post_order(order: valid_payload[:order].merge(
          items: [{ ticket_type_id: 999_999, quantity: 1 }]
        ))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 when requesting more than available" do
        ga_ticket.update!(capacity: 5, sold_count: 4)
        post_order(order: valid_payload[:order].merge(
          items: [{ ticket_type_id: ga_ticket.id, quantity: 2 }]
        ))
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_response["errors"].first).to match(/Only 1 ticket/)
      end

      it "returns 422 for sold-out ticket type" do
        ga_ticket.update!(sold_count: ga_ticket.capacity)
        post_order(order: valid_payload[:order].merge(
          items: [{ ticket_type_id: ga_ticket.id, quantity: 1 }]
        ))
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 for inactive ticket type" do
        ga_ticket.update!(active: false)
        post_order(order: valid_payload[:order].merge(
          items: [{ ticket_type_id: ga_ticket.id, quantity: 1 }]
        ))
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "price snapshot integration" do
      it "charges the price at purchase time, ignoring subsequent promoter changes" do
        original_price = ga_ticket.price_cents

        post_order(order: {
          customer_email: "snapshot@example.com",
          customer_name:  "Snapshot Test",
          items: [{ ticket_type_id: ga_ticket.id, quantity: 1 }]
        })
        expect(response).to have_http_status(:created)

        # Promoter changes price after the purchase
        ga_ticket.update!(price_cents: 9999)

        order_id = json_response["data"]["id"]
        get "/api/v1/orders/#{order_id}"
        item = json_response["data"]["items"].first
        expect(item["unit_price_cents"]).to eq(original_price)
        expect(item["unit_price_cents"]).not_to eq(9999)
      end
    end
  end

  # -------------------------------------------------------------------------
  # GET /api/v1/orders/:id
  # -------------------------------------------------------------------------
  describe "GET /api/v1/orders/:id" do
    let!(:order) do
      create(:order, customer_email: "bob@example.com", customer_name: "Bob")
    end
    let!(:order_item) do
      create(:order_item,
        order:           order,
        ticket_type:     ga_ticket,
        quantity:        1,
        unit_price_cents: ga_ticket.price_cents,
        subtotal_cents:  ga_ticket.price_cents)
    end

    context "lookup by numeric id" do
      it "returns the order" do
        get "/api/v1/orders/#{order.id}"
        expect(response).to have_http_status(:ok)
        expect(json_response["data"]["id"]).to eq(order.id)
      end

      it "includes order items" do
        get "/api/v1/orders/#{order.id}"
        expect(json_response["data"]["items"]).to be_an(Array)
        expect(json_response["data"]["items"].length).to eq(1)
      end
    end

    context "lookup by confirmation number" do
      it "returns the order" do
        get "/api/v1/orders/#{order.confirmation_number}"
        expect(response).to have_http_status(:ok)
        expect(json_response["data"]["confirmation_number"]).to eq(order.confirmation_number)
      end
    end

    context "with email guard" do
      it "returns the order when email matches" do
        get "/api/v1/orders/#{order.id}?email=bob@example.com"
        expect(response).to have_http_status(:ok)
      end

      it "returns 404 when email does not match" do
        get "/api/v1/orders/#{order.id}?email=hacker@evil.com"
        expect(response).to have_http_status(:not_found)
      end
    end

    it "returns 404 for unknown order" do
      get "/api/v1/orders/999999"
      expect(response).to have_http_status(:not_found)
    end
  end

  # -------------------------------------------------------------------------
  # End-to-end purchase flow
  # -------------------------------------------------------------------------
  describe "end-to-end purchase flow" do
    it "can browse events, check ticket types, purchase, and retrieve the order" do
      # Step 1: Browse events
      get "/api/v1/events"
      expect(response).to have_http_status(:ok)
      event_data = json_response["data"].find { |e| e["id"] == event.id }
      expect(event_data).to be_present

      # Step 2: View ticket types for the event
      get "/api/v1/events/#{event.id}/ticket_types"
      expect(response).to have_http_status(:ok)
      tt_ids = json_response["data"].map { |t| t["id"] }
      expect(tt_ids).to include(ga_ticket.id)

      # Step 3: Purchase tickets
      post_order(order: {
        customer_email: "e2e@example.com",
        customer_name:  "E2E User",
        items: [{ ticket_type_id: ga_ticket.id, quantity: 3 }]
      })
      expect(response).to have_http_status(:created)
      confirmation = json_response["data"]["confirmation_number"]

      # Step 4: Look up the order by confirmation number
      get "/api/v1/orders/#{confirmation}?email=e2e@example.com"
      expect(response).to have_http_status(:ok)
      expect(json_response["data"]["items"].first["quantity"]).to eq(3)

      # Step 5: Verify inventory was decremented
      get "/api/v1/events/#{event.id}/ticket_types"
      tt_data = json_response["data"].find { |t| t["id"] == ga_ticket.id }
      expect(tt_data["sold_out"]).to be false
      expect(tt_data["available_count"]).to eq(ga_ticket.capacity - 3)
    end
  end
end

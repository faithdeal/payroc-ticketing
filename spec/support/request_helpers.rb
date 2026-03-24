module RequestHelpers
  def json_response
    JSON.parse(response.body)
  end

  def post_order(payload)
    post "/api/v1/orders",
      params: payload.to_json,
      headers: { "Content-Type" => "application/json", "Accept" => "application/json" }
  end
end

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
end

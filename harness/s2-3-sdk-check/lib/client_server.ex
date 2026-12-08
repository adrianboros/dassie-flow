defmodule S23.ClientServer do
  @moduledoc """
  The client's own wallet address, its key set and its finish URI, on
  `https://localhost:<port>`, as Dassie's `tests/e2e/third_party_test.ts` serves
  them for the reference client. The node, as authorisation server, fetches the
  client's key set from `<wallet address>/jwks.json`.
  """
  use Plug.Router

  plug :match
  plug :dispatch

  get "/client/jwks.json" do
    json(conn, %{"keys" => [:persistent_term.get(:s23_jwk)]})
  end

  get "/client" do
    origin = :persistent_term.get(:s23_origin)

    json(conn, %{
      "id" => origin <> "/client",
      "publicName" => "S2.3 SDK check",
      "assetCode" => "USD",
      "assetScale" => 9,
      "authServer" => origin <> "/auth",
      "resourceServer" => origin
    })
  end

  get "/finish" do
    conn = Plug.Conn.fetch_query_params(conn)
    send(:persistent_term.get(:s23_waiter), {:finish, conn.query_params})

    conn
    |> Plug.Conn.put_resp_content_type("text/plain")
    |> Plug.Conn.send_resp(200, "Back at the S2.3 SDK check. You can close this tab.")
  end

  match _ do
    Plug.Conn.send_resp(conn, 404, "Not Found")
  end

  defp json(conn, data) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(200, Jason.encode!(data))
  end
end

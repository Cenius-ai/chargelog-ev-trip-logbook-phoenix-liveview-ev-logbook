defmodule ChargelogWeb.ErrorHTMLTest do
  use ChargelogWeb.ConnCase, async: false

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  test "404 keeps the product shell and offers a way back" do
    html = render_to_string(ChargelogWeb.ErrorHTML, "404", "html", [])

    assert html =~ "That page does not exist"
    assert html =~ "Chargelog"
    assert html =~ ~s{href="/"}
  end

  test "500 stays generic and never leaks internals" do
    html = render_to_string(ChargelogWeb.ErrorHTML, "500", "html", [])

    assert html =~ "Something went wrong on our side"
    refute html =~ "Exception"
  end
end

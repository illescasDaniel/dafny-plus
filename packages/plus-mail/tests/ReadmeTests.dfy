// What README.md shows.
module PlusMailReadme {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Mail
  import Plus.Smtp

  method Order(server: Smtp.Server, email: string, name: string, bill: seq<uint8>) returns (r: Result<(), Smtp.Error>) {
    var message := Mail.Message(
      from := Mail.Address("shop@example.com", "The shop"),
      to := [Mail.Address(email, name)],
      subject := "Your order, " + name,
      text := "It is on its way.",
      html := Some("<p>It is <b>on its way</b>.</p>"),
      attachments := [Mail.Attachment("bill.pdf", bill, "application/pdf")]);

    var sent := Smtp.Send(server, message);
    return sent;
  }

  method {:test} IsAsShown() {
    // Port 1 of this machine: nobody is there.
    var server := Smtp.Server("127.0.0.1", port := 1);
    var r := Order(server, "ana@example.com", "Ana\r\nBcc: all@example.com", [1, 2]);
    expect r.Failure? && r.error.NoConnection?;
    r := Order(server, "ana@example.com>\r\nRCPT TO:<all@example.com", "Ana", []);
    expect r.Failure? && r.error.BadMessage?;
  }
}

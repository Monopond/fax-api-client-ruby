# Monopond outgoing fax client for Ruby

Use [this Savon client](src/monopondSOAPClient.rb) to prepare a fax, check its status or control delivery. It wraps five SOAP v2.1 operations (`sendFax`, `faxStatus`, `pauseFax`, `resumeFax` and `stopFax`). The [outgoing API guide](https://github.com/Monopond/fax-api/wiki/Outgoing-Fax-SOAP-API) covers references, options and status values.

## Run offline

Start in the repository root with Ruby 3.4 and Bundler. The installation step downloads gems. The demo and tests run offline without an account.

```sh
cd src
bundle install
bundle exec ruby main.rb
bundle exec ruby client_test.rb
```

[The demo](src/main.rb) builds a SOAP request in memory with dummy credentials, a non-dialable destination and a sample document. It prints the request size, `No fax sent.` and the eight operations in the [bundled WSDL](src/fax-v2.1.wsdl). The tests check the XML against the schema in that file.

## Prepare a fax without sending

Save the following as `src/preview.rb` and run `bundle exec ruby preview.rb` from `src`. The preview uses the same XML serializer as `sendFax`. Print only the size because the body includes the password and document.

```ruby
require 'base64'
require_relative 'monopondSOAPClient'

wsdl = File.join(__dir__, 'fax-v2.1.wsdl')
client = MonopondSOAPClientV2.new(WSSEToken.new('demo', 'offline'), wsdl)
document = MonopondDocument.new('sample.txt', Base64.strict_encode64('Sample document'))
message = MonopondFaxMessage.new('example-reference', 'EXAMPLE-ONLY')
request = MonopondSendFaxRequest.new([message], [document])
preview = client.build_send_fax_request(request)
puts "Prepared #{preview.body.bytesize} bytes"
```

Pass shared documents on the request as shown above. For a different document per recipient, set `message.documents = [document]` on each message and pass `nil` as the second argument to `MonopondSendFaxRequest.new`.

## Look up an existing message in production

**The bundled WSDL points to production.** Loading it from disk only avoids fetching the WSDL. Calling any of the five API operations still contacts the service. For testing, ask Monopond Support for a test WSDL and credentials. The legacy `MPENV::TEST` URL is unverified.

For a live read, set the three environment variables below outside source control. Supply a message reference from your account. Save the example as `src/status.rb` and run `bundle exec ruby status.rb` from `src`.

```ruby
require_relative 'monopondSOAPClient'

token = WSSEToken.new(ENV.fetch('MONOPOND_USERNAME'), ENV.fetch('MONOPOND_PASSWORD'))
client = MonopondSOAPClientV2.new(token, MPENV::PRODUCTION)
request = MonopondFaxStatusRequest.new
request.messageRef = ENV.fetch('MONOPOND_MESSAGE_REF')
request.verbosity = 'results'
response = client.faxStatus(request)
response.faxMessages.each do |fax|
  puts fax.status
  Array(fax.faxResults).each { |attempt| puts attempt.result }
end
```

`MPENV::PRODUCTION` uses the service address in the [v2.1 WSDL](https://faxapi.monopond.com/api/fax/v2.1?wsdl). The XML namespace identifies message types. SOAP faults propagate to the caller.

Status and control requests require a nonblank reference. Use `messageRef` for a single message. A `sendRef` or `broadcastRef` can affect multiple messages.

**Sending can incur charges.** Before calling `client.sendFax(request)`, use a unique reference and an authorized destination. If a submission times out, check its status before retrying.

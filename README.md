# Monopond outgoing fax client for Ruby

This example wraps five SOAP v2.1 operations using Savon. It supports `sendFax`, `faxStatus`, `pauseFax`, `resumeFax` and `stopFax`. See the [outgoing API guide](https://github.com/Monopond/fax-api/wiki/Outgoing-Fax-SOAP-API) for the reference types, options and status values.

## Run offline

Tested with Ruby 3.4 and Bundler. From this repository run

```sh
cd src
bundle install
bundle exec ruby client_test.rb
bundle exec ruby main.rb
```

The sample lists all operations in the bundled WSDL. The tests check the XML against the embedded schema. Neither command contacts Monopond. The bundled WSDL **does contain the production address**. Calling client methods with it would contact production.

## Look up an existing message

The following example makes a live read. Set credentials outside source control and use an existing message reference from your account. Run from `src` with `bundle exec ruby`.

```ruby
require_relative 'monopondSOAPClient'

token = WSSEToken.new(ENV.fetch('MONOPOND_USERNAME'), ENV.fetch('MONOPOND_PASSWORD'))
client = MonopondSOAPClientV2.new(token, MPENV::PRODUCTION)
request = MonopondFaxStatusRequest.new
request.messageRef = ENV.fetch('MONOPOND_MESSAGE_REF')
response = client.faxStatus(request)
response.faxMessages.each { |fax| puts fax.status }
```

`MPENV::PRODUCTION` uses the [v2.1 WSDL](https://faxapi.monopond.com/api/fax/v2.1?wsdl). The XML namespace identifies message types. Use the service address in the WSDL for requests. For testing, obtain a test WSDL and credentials from Monopond Support and pass that WSDL explicitly. The legacy `TEST` URL is unverified.

## Prepare a fax without sending

```ruby
require 'base64'
require_relative 'monopondSOAPClient'

document = MonopondDocument.new('sample.txt', Base64.strict_encode64('Sample document'))
document.order = 0
message = MonopondFaxMessage.new('example-reference', '000')
request = MonopondSendFaxRequest.new([message], [document])
```

Use a unique reference and an authorized destination before calling `client.sendFax(request)`. Sending can incur charges. Check status before retrying an uncertain submission. Avoid logging SOAP envelopes because they contain credentials and document data.

Status and control requests require a nonblank reference. Specify `messageRef` to target a single message. Send or broadcast references can affect multiple messages. SOAP faults propagate to the caller.

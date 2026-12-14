require 'base64'
require_relative 'monopondSOAPClient'

module OfflineExample
  def self.prepare(client)
    document = MonopondDocument.new('sample.txt', Base64.strict_encode64('Sample document'))
    message = MonopondFaxMessage.new('example-reference', 'EXAMPLE-ONLY')
    request = MonopondSendFaxRequest.new([message], [document])
    client.build_send_fax_request(request)
  end
end

if $PROGRAM_NAME == __FILE__
  wsdl = File.join(__dir__, 'fax-v2.1.wsdl')
  client = MonopondSOAPClientV2.new(WSSEToken.new('demo', 'offline'), wsdl)
  preview = OfflineExample.prepare(client)
  # SOAP bodies contain credentials and document data. Print only the size.
  puts "Prepared SendFaxRequest (#{preview.body.bytesize} bytes). No fax sent."
  puts 'Operations in the bundled WSDL', client.client.operations
end

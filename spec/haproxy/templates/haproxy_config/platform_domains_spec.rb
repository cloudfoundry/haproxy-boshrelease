# frozen_string_literal: true

require 'rspec'

describe 'platform domain access' do
  let(:properties) { { 'ssl_pem' => 'ssl pem contents', 'enable_4443' => true } }
  let(:config) { parse_haproxy_config(template.render({ 'ha_proxy' => properties })) }

  %w[http-in https-in wss-in].each do |frontend|
    context "with #{frontend}" do
      let(:rules) { config["frontend #{frontend}"] }

      it 'does not enable platform access control by default' do
        expect(rules.grep(/platform_domain/)).to be_empty
      end

      context 'with platform domains and no internal domains' do
        let(:properties) { super().merge('platform_domains' => ['concourse.example.com', 'Platform.Example.COM.']) }

        it 'restricts exact hostnames to the existing trusted CIDRs' do
          expect(rules).to include('acl private src -f /var/vcap/jobs/haproxy/config/trusted_domain_cidrs.txt')
          expect(rules).to include('acl platform_domain hdr(host),host_only -i concourse.example.com Platform.Example.COM.')
          expect(rules).to include('http-request deny status 403 if platform_domain !private')
          expect(rules.grep(/acl internal /)).to be_empty
        end

        context 'with internal domains as well' do
          let(:properties) { super().merge('internal_only_domains' => ['.internal.example.com']) }

          it 'shares the trusted source ACL and enforces both policies' do
            expect(rules.count('acl private src -f /var/vcap/jobs/haproxy/config/trusted_domain_cidrs.txt')).to eq(1)
            expect(rules).to include('http-request deny status 403 if platform_domain !private')
            expect(rules).to include('http-request deny if internal !private')
          end
        end
      end

      context 'with internal domains only' do
        let(:properties) { super().merge('internal_only_domains' => ['.internal.example.com']) }

        it 'preserves the existing internal-domain policy' do
          expect(rules).to include('acl private src -f /var/vcap/jobs/haproxy/config/trusted_domain_cidrs.txt')
          expect(rules).to include('http-request deny if internal !private')
          expect(rules.grep(/platform_domain/)).to be_empty
        end
      end
    end
  end
end

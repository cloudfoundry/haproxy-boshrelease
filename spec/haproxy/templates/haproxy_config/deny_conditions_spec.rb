# frozen_string_literal: true

require 'rspec'

describe 'config/haproxy.config deny condition dry runs' do
  %w[http-in https-in wss-in].each do |frontend_name|
    context "with the #{frontend_name} frontend" do
      subject(:frontend) do
        parse_haproxy_config(template.render({ 'ha_proxy' => properties }))["frontend #{frontend_name}"]
      end

      let(:properties) do
        {
          'ssl_pem' => 'ssl pem contents',
          'enable_4443' => true,
          'http_request_deny_conditions' => conditions
        }
      end

      let(:condition) do
        {
          'condition' => [{
            'acl_name' => 'forwarded_url',
            'acl_rule' => 'req.fhdr_cnt(X-Cf-Forwarded-Url) gt 0'
          }, {
            'acl_name' => 'has_signature',
            'acl_rule' => 'req.fhdr_cnt(X-Cf-Proxy-Signature) gt 0',
            'negate' => true
          }]
        }
      end
      let(:conditions) { [condition] }
      let(:deny_rule) { 'http-request deny if forwarded_url !has_signature' }
      let(:enforced_marker) do
        'http-request set-var-fmt(txn.block_reason) "blocked by custom acl(s) forwarded_url !has_signature " if forwarded_url !has_signature'
      end
      let(:dry_run_marker) do
        'http-request set-var-fmt(txn.block_reason) "dry-run: would block by custom acl(s) forwarded_url !has_signature " if forwarded_url !has_signature'
      end

      it 'enforces conditions when dry_run is omitted' do
        expect(frontend).to include(enforced_marker, deny_rule)
        expect(frontend).not_to include(dry_run_marker)
      end

      context 'when dry_run is false' do
        let(:conditions) { [condition.merge('dry_run' => false)] }

        it 'keeps the existing marker and deny' do
          expect(frontend).to include(enforced_marker, deny_rule)
          expect(frontend).not_to include(dry_run_marker)
        end
      end

      context 'when dry_run is true' do
        let(:conditions) { [condition.merge('dry_run' => true)] }

        it 'logs the same conjunction and negation without denying' do
          expect(frontend).to include(
            'acl forwarded_url req.fhdr_cnt(X-Cf-Forwarded-Url) gt 0',
            'acl has_signature req.fhdr_cnt(X-Cf-Proxy-Signature) gt 0',
            dry_run_marker
          )
          expect(frontend).not_to include(enforced_marker, deny_rule)
          expect(frontend.grep(/^http-request (?:allow|accept)(?: |$)/)).to be_empty
        end

        context 'when followed by an enforcing condition' do
          let(:conditions) do
            super() + [{
              'condition' => [{
                'acl_name' => 'blocked_host',
                'acl_rule' => 'hdr_beg(host) -i blocked'
              }]
            }]
          end

          it 'keeps the later marker and deny after the dry-run marker' do
            later_marker = 'http-request set-var-fmt(txn.block_reason) "blocked by custom acl(s) blocked_host " if blocked_host'
            later_deny = 'http-request deny if blocked_host'
            expect(frontend).to include(dry_run_marker, later_marker, later_deny)
            expect(frontend).not_to include(deny_rule)
            expect(frontend.index(dry_run_marker)).to be < frontend.index(later_marker)
            expect(frontend.index(later_marker)).to be < frontend.index(later_deny)
          end
        end
      end
    end
  end
end

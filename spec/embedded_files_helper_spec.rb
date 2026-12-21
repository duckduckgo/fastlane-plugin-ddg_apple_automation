describe Fastlane::Helper::EmbeddedFilesHelper do
  describe "#verify_file_updates_allowed" do
    subject { Fastlane::Helper::EmbeddedFilesHelper.verify_file_updates_allowed(platform, filenames, "Unexpected modified file") }

    context "on iOS" do
      let(:platform) { "ios" }

      context "with the embedded files update_embedded.sh writes" do
        let(:filenames) do
          [
            "LocalPackages/BrowserPrivacy/Sources/EmbeddedPrivacyConfiguration/AppPrivacyConfigurationDataProvider.swift",
            "LocalPackages/BrowserPrivacy/Sources/BrowserPrivacy/ContentBlocker/AppTrackerDataSetProvider.swift",
            "LocalPackages/BrowserPrivacy/Sources/EmbeddedPrivacyConfiguration/ios-config.json",
            "LocalPackages/BrowserPrivacy/Sources/BrowserPrivacy/ContentBlocker/Domain/trackerData.json"
          ]
        end

        it "allows them" do
          expect { subject }.not_to raise_error
        end
      end

      context "with a file outside the embedded files" do
        let(:filenames) { ["LocalPackages/BrowserPrivacy/Sources/BrowserPrivacy/ContentBlocker/ContentBlocking.swift"] }

        it "aborts" do
          expect { subject }.to raise_error(FastlaneCore::Interface::FastlaneCommonException, "Unexpected modified file: LocalPackages/BrowserPrivacy/Sources/BrowserPrivacy/ContentBlocker/ContentBlocking.swift.")
        end
      end
    end

    context "on macOS" do
      let(:platform) { "macos" }

      context "with the embedded files update_embedded.sh writes" do
        let(:filenames) do
          [
            "DuckDuckGo/ContentBlocker/AppPrivacyConfigurationDataProvider.swift",
            "DuckDuckGo/ContentBlocker/AppTrackerDataSetProvider.swift",
            "DuckDuckGo/ContentBlocker/Resources/trackerData.json",
            "DuckDuckGo/ContentBlocker/Resources/macos-config.json",
            "../SharedPackages/DataBrokerProtectionCore/Sources/DataBrokerProtectionCore/BundleResources/JSON/example.json"
          ]
        end

        it "allows them" do
          expect { subject }.not_to raise_error
        end
      end

      context "with a file outside the embedded files" do
        let(:filenames) { ["DuckDuckGo/ContentBlocker/ContentBlocking.swift"] }

        it "aborts" do
          expect { subject }.to raise_error(FastlaneCore::Interface::FastlaneCommonException, "Unexpected modified file: DuckDuckGo/ContentBlocker/ContentBlocking.swift.")
        end
      end
    end
  end
end

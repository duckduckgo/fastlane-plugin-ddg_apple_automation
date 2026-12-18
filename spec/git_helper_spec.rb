describe Fastlane::Helper::GitHelper do
  let(:repo_name) { "repo_name" }
  let(:branch) { "branch" }
  let(:base_branch) { "base_branch" }
  let(:github_token) { "github_token" }
  let(:client) { double("client") }

  shared_context "common setup" do
    before do
      allow(Octokit::Client).to receive(:new).and_return(client)
      allow(client).to receive(:last_response).and_return(double(rels: {}))
      allow(Fastlane::UI).to receive(:message)
      allow(Fastlane::UI).to receive(:success)
      allow(Fastlane::UI).to receive(:important)
    end
  end

  describe "#merge_branch" do
    subject { described_class.merge_branch(repo_name, branch, base_branch, github_token) }

    include_context "common setup"

    it "merges locally and reports success without calling the GitHub merge API" do
      expect(Fastlane::Helper::LocalGitMergeHelper).to receive(:merge).with(repo_name, branch, base_branch, github_token)
      expect(client).not_to receive(:merge)

      subject

      expect(Fastlane::UI).to have_received(:success).with("Merged #{branch} branch to #{base_branch}")
    end

    it "preserves merge failure reporting" do
      allow(Fastlane::Helper::LocalGitMergeHelper).to receive(:merge).and_raise("merge conflict")

      expect { subject }.to raise_error("merge conflict")
      expect(Fastlane::UI).to have_received(:important).with("Failed to merge #{branch} branch to #{base_branch}: merge conflict")
    end
  end

  describe "#delete_branch" do
    subject { Fastlane::Helper::GitHelper.delete_branch(repo_name, branch, github_token) }

    include_context "common setup"

    context "when delete is successful" do
      before do
        allow(client).to receive(:delete_branch)
      end

      it "reports success" do
        expect { subject }.not_to raise_error

        expect(client).to have_received(:delete_branch).with(repo_name, branch)
        expect(Fastlane::UI).to have_received(:success).with("Deleted #{branch}")
      end
    end

    context "when delete fails" do
      before do
        allow(client).to receive(:delete_branch).and_raise(StandardError)
      end

      it "shows error" do
        expect { subject }.to raise_error(StandardError)

        expect(client).to have_received(:delete_branch).with(repo_name, branch)
        expect(Fastlane::UI).to have_received(:important).with("Failed to delete #{branch} branch: StandardError")
      end
    end
  end

  describe "#find_latest_marketing_version" do
    subject { Fastlane::Helper::GitHelper.find_latest_marketing_version("token", "ios") }

    before do
      @client = double
      allow(Octokit::Client).to receive(:new).and_return(@client)
    end

    it "returns the latest marketing version" do
      allow(@client).to receive(:releases).and_return(
        [
          double(tag_name: '2.0.0-1', prerelease: true),
          double(tag_name: '2.0.0-0+ios', prerelease: true),
          double(tag_name: '1.0.0', prerelease: false),
          double(tag_name: '1.0.0-1', prerelease: true),
          double(tag_name: '1.0.0-0', prerelease: true)
        ]
      )

      expect(subject).to eq("2.0.0")
    end

    it "strips build number and platform suffix from the latest marketing version" do
      allow(@client).to receive(:releases).and_return(
        [
          double(tag_name: '2.0.0-1+ios', prerelease: true)
        ]
      )

      expect(subject).to eq("2.0.0")
    end

    it "strips platform suffix from the latest marketing version when it's a public release" do
      allow(@client).to receive(:releases).and_return(
        [
          double(tag_name: '2.0.0+ios', prerelease: true)
        ]
      )

      expect(subject).to eq("2.0.0")
    end

    describe "when there is no latest release" do
      it "shows error" do
        allow(@client).to receive(:releases).and_return([])
        allow(Fastlane::UI).to receive(:user_error!)

        subject

        expect(Fastlane::UI).to have_received(:user_error!).with("Failed to find latest marketing version")
      end
    end

    describe "when latest release is not a valid semver" do
      it "shows error" do
        allow(@client).to receive(:releases).and_return([double(tag_name: '1.0+ios', prerelease: true)])
        allow(Fastlane::UI).to receive(:user_error!)

        subject

        expect(Fastlane::UI).to have_received(:user_error!).with("Invalid marketing version: 1.0, expected format: MAJOR.MINOR.PATCH")
      end
    end
  end

  describe "#extract_version_from_tag_name" do
    it "returns the version" do
      expect(extract_version_from_tag_name("1.0.0")).to eq("1.0.0")
      expect(extract_version_from_tag_name("v1.0.0")).to eq("v1.0.0")
      expect(extract_version_from_tag_name("1.105.0-251")).to eq("1.105.0")
    end

    def extract_version_from_tag_name(tag_name)
      Fastlane::Helper::GitHelper.extract_version_from_tag_name(tag_name)
    end
  end

  describe "#extract_version_from_branch_name" do
    it "returns the version" do
      expect(extract_version_from_branch_name("main")).to be_nil
      expect(extract_version_from_branch_name("feature/test")).to be_nil
      expect(extract_version_from_branch_name("release/1.2.3")).to eq("1.2.3")
      expect(extract_version_from_branch_name("release/ios/1.2.3")).to eq("1.2.3")
      expect(extract_version_from_branch_name("release/macos/1.2.3")).to eq("1.2.3")
      expect(extract_version_from_branch_name("release/macos/some-text")).to be_nil
      expect(extract_version_from_branch_name("release/macos/1.2")).to be_nil
    end

    def extract_version_from_branch_name(branch_name)
      Fastlane::Helper::GitHelper.extract_version_from_branch_name(branch_name)
    end
  end

  describe "#validate_semver" do
    it "validates semantic version" do
      expect(validate_semver("1.0.0")).to be_truthy
      expect(validate_semver("0.0.0")).to be_truthy
      expect(validate_semver("7.136.1")).to be_truthy

      expect(validate_semver("v1.0.0")).to be_falsy
      expect(validate_semver("7.1")).to be_falsy
      expect(validate_semver("1.105.0-251")).to be_falsy
      expect(validate_semver("1005")).to be_falsy
    end

    def validate_semver(version)
      Fastlane::Helper::GitHelper.validate_semver(version)
    end
  end

  describe "#latest_release" do
    subject { Fastlane::Helper::GitHelper.latest_release(repo_name, prerelease, platform, github_token, allow_drafts: allow_drafts) }
    let(:allow_drafts) { false }

    include_context "common setup"

    context "when no releases matching platform are found" do
      let(:platform) { "ios" }
      let(:prerelease) { false }

      before do
        allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
          [
            double(tag_name: "2.0.0+macos", prerelease: false),
            double(tag_name: "1.0.0+macos", prerelease: false)
          ]
        )
      end

      it "returns nil" do
        expect(subject).to be_nil
      end
    end

    context "when the latest public release is a release branch freeze draft" do
      let(:platform) { "ios" }
      let(:prerelease) { false }

      before do
        allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
          [
            double(tag_name: "", name: "1.1.0+ios", prerelease: false, draft: true),
            double(tag_name: "1.1.0-2+ios", prerelease: true),
            double(tag_name: "1.0.0+ios", prerelease: false)
          ]
        )
      end

      it "returns the latest published public release" do
        expect(subject.tag_name).to eq("1.0.0+ios")
      end

      context "and drafts are allowed" do
        let(:allow_drafts) { true }

        it "returns the draft" do
          expect(subject.name).to eq("1.1.0+ios")
        end
      end
    end

    context "when platform is not provided" do
      let(:platform) { nil }

      context "and prerelease is true" do
        let(:prerelease) { true }

        before do
          allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
            [
              double(tag_name: "1.2.3-4", prerelease: true),
              double(tag_name: "1.2.2-3", prerelease: true),
              double(tag_name: "1.2.3", prerelease: false)
            ]
          )
        end

        it "returns the latest prerelease" do
          expect(subject.tag_name).to eq("1.2.3-4")
        end
      end

      context "and prerelease is false" do
        let(:prerelease) { false }

        before do
          allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
            [
              double(tag_name: "2.0.0-1", prerelease: true),
              double(tag_name: "1.0.0", prerelease: false),
              double(tag_name: "1.0.0-1", prerelease: true)
            ]
          )
        end

        it "returns the latest full release" do
          expect(subject.tag_name).to eq("1.0.0")
        end
      end
    end

    context "when platform is provided" do
      let(:platform) { "ios" }

      context "and prerelease is true" do
        let(:prerelease) { true }

        before do
          allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
            [
              double(tag_name: "2.0.0+ios", prerelease: false),
              double(tag_name: "1.0.0-1+macos", prerelease: true),
              double(tag_name: "2.0.0-1+ios", prerelease: true),
              double(tag_name: "1.0.0-1+ios", prerelease: true)
            ]
          )
        end

        it "returns the latest prerelease with the platform suffix" do
          expect(subject.tag_name).to eq("2.0.0-1+ios")
        end
      end

      context "and prerelease is false" do
        let(:prerelease) { false }

        before do
          allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
            [
              double(tag_name: "1.1.0-0+ios", prerelease: true),
              double(tag_name: "1.0.0+macos", prerelease: false),
              double(tag_name: "1.0.0+ios", prerelease: false),
              double(tag_name: "1.0.0-1+ios", prerelease: true)
            ]
          )
        end

        it "returns the latest full release with the platform suffix" do
          expect(subject.tag_name).to eq("1.0.0+ios")
        end
      end
    end

    context "when allow_drafts is true" do
      let(:allow_drafts) { true }
      let(:platform) { "ios" }

      context "and prerelease is false" do
        let(:prerelease) { false }

        before do
          allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(
            [
              double(tag_name: "2.0.0+ios", prerelease: false, draft: true),
              double(tag_name: "2.0.0-1+ios", prerelease: true),
              double(tag_name: "2.0.0-1+ios", prerelease: true),
              double(tag_name: "1.0.0+ios", prerelease: false)
            ]
          )
        end

        it "returns the latest public release that is a draft" do
          expect(subject.tag_name).to eq("2.0.0+ios")
        end
      end
    end

    context "when the matching release is on a later page and an earlier page is not full" do
      let(:platform) { "macos" }
      let(:prerelease) { false }

      before do
        page1 = Array.new(24) { double(tag_name: "1.1.0-2+macos", prerelease: true) }
        allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 1).and_return(page1)
        allow(client).to receive(:releases).with(repo_name, per_page: 25, page: 2).and_return(
          [double(tag_name: "1.0.0+macos", prerelease: false)]
        )
        allow(client).to receive(:last_response).and_return(double(rels: { next: double }), double(rels: {}))
      end

      it "follows the next page link" do
        expect(subject.tag_name).to eq("1.0.0+macos")
      end
    end
  end

  describe "#find_latest_public_release_tag" do
    subject { Fastlane::Helper::GitHelper.find_latest_public_release_tag(repo_name, platform, github_token) }
    let(:platform) { "macos" }

    include_context "common setup"

    context "when latest public release is a published release" do
      before do
        allow(Fastlane::Helper::GitHelper).to receive(:latest_release)
          .with(repo_name, false, platform, github_token, allow_drafts: true)
          .and_return(double(tag_name: "1.0.0+macos", draft: false))
      end

      it "returns the release tag_name" do
        expect(subject).to eq("1.0.0+macos")
      end
    end

    context "when latest public release is a draft" do
      before do
        allow(Fastlane::Helper::GitHelper).to receive(:latest_release)
          .with(repo_name, false, platform, github_token, allow_drafts: true)
          .and_return(double(name: "1.0.0+macos", tag_name: "", draft: true))
        allow(Fastlane::Helper::GitHelper).to receive(:find_latest_internal_release_for_version)
          .with(repo_name, platform, "1.0.0", github_token)
          .and_return(double(tag_name: "1.0.0-123+macos"))
      end

      it "returns the latest internal release tag for the draft version" do
        expect(subject).to eq("1.0.0-123+macos")
      end
    end

    context "when latest public release is a draft and no internal release is found for that version" do
      before do
        allow(Fastlane::Helper::GitHelper).to receive(:latest_release)
          .with(repo_name, false, platform, github_token, allow_drafts: true)
          .and_return(double(name: "1.0.0+macos", tag_name: "", draft: true))
        allow(Fastlane::Helper::GitHelper).to receive(:find_latest_internal_release_for_version)
          .with(repo_name, platform, "1.0.0", github_token)
          .and_return(nil)
        allow(Fastlane::UI).to receive(:user_error!)
      end

      it "shows error" do
        subject
        expect(Fastlane::UI).to have_received(:user_error!).with("Failed to find latest internal release for version 1.0.0")
      end
    end

    context "when no public release is found" do
      before do
        allow(Fastlane::Helper::GitHelper).to receive(:latest_release)
          .with(repo_name, false, platform, github_token, allow_drafts: true)
          .and_return(nil)
      end

      it "returns nil" do
        expect(subject).to be_nil
      end
    end
  end

  describe "#find_latest_internal_release_for_version" do
    subject { Fastlane::Helper::GitHelper.find_latest_internal_release_for_version(repo_name, platform, version, github_token) }
    let(:platform) { "macos" }
    let(:version) { "1.0.0" }

    include_context "common setup"

    context "when a matching internal release exists on the first page" do
      before do
        allow(client).to receive(:releases)
          .with(repo_name, per_page: 25, page: 1)
          .and_return([
                        double(tag_name: "1.1.0-2+macos", prerelease: true),
                        double(tag_name: "1.0.0-5+macos", prerelease: true)
                      ])
      end

      it "returns the first matching release" do
        expect(subject.tag_name).to eq("1.0.0-5+macos")
      end
    end

    context "when a matching internal release exists on a later page" do
      before do
        page1 = Array.new(25) { double(tag_name: "1.1.0-2+macos", prerelease: true) }
        allow(client).to receive(:releases)
          .with(repo_name, per_page: 25, page: 1)
          .and_return(page1)
        allow(client).to receive(:releases)
          .with(repo_name, per_page: 25, page: 2)
          .and_return([double(tag_name: "1.0.0-5+macos", prerelease: true)])
        allow(client).to receive(:last_response).and_return(double(rels: { next: double }), double(rels: {}))
      end

      it "returns the matching release from the later page" do
        expect(subject.tag_name).to eq("1.0.0-5+macos")
      end
    end

    context "when no matching internal release exists" do
      before do
        allow(client).to receive(:releases)
          .with(repo_name, per_page: 25, page: 1)
          .and_return([double(tag_name: "2.0.0-1+macos", prerelease: true)])
      end

      it "returns nil" do
        expect(subject).to be_nil
      end
    end

    context "when no releases exist" do
      before do
        allow(client).to receive(:releases)
          .with(repo_name, per_page: 25, page: 1)
          .and_return([])
      end

      it "returns nil" do
        expect(subject).to be_nil
      end
    end
  end

  describe "#delete_release" do
    subject { Fastlane::Helper::GitHelper.delete_release(release_url, github_token) }
    let(:release_url) { "https://api.github.com/repos/duckduckgo/apple-browsers/releases/1234567890" }

    include_context "common setup"

    before do
      allow(client).to receive(:delete_release)
    end

    it "deletes the release" do
      subject
      expect(client).to have_received(:delete_release).with(release_url)
    end
  end

  describe "#freeze_release_branch" do
    subject { Fastlane::Helper::GitHelper.freeze_release_branch(platform, github_token, other_action) }
    let(:other_action) { double(set_github_release: nil) }
    let(:platform) { "ios" }
    let(:latest_release_name) { "1.0.0+ios" }
    let(:latest_marketing_version) { "1.0.1" }

    include_context "common setup"

    before do
      allow(Fastlane::Helper::GitHelper).to receive(:find_latest_marketing_version).and_return(latest_marketing_version)
      allow(Fastlane::Helper::GitHelper).to receive(:latest_release).and_return(double(name: latest_release_name))
      allow(other_action).to receive(:set_github_release)
    end

    context "when the release branch is already frozen" do
      let(:latest_release_name) { "1.0.1+ios" }

      it "does not create a draft public release" do
        subject
        expect(other_action).not_to have_received(:set_github_release)
      end
    end

    context "when the release branch is not frozen" do
      it "creates a draft public release" do
        subject

        expect(other_action).to have_received(:set_github_release).with(
          api_bearer: github_token,
          description: a_string_including("This draft release is here to indicate that the release branch is frozen."),
          is_draft: true,
          is_prerelease: false,
          name: "1.0.1+ios",
          repository_name: Fastlane::Helper::GitHelper.repo_name,
          tag_name: ""
        )
      end
    end
  end

  describe "#assert_release_branch_is_not_frozen" do
    subject { Fastlane::Helper::GitHelper.assert_release_branch_is_not_frozen(release_branch, platform, "github_token") }
    let(:release_branch) { "release/ios/1.0.1" }
    let(:platform) { "ios" }

    include_context "common setup"

    before do
      allow(Fastlane::Helper::GitHelper).to receive(:latest_release).and_return(double(name: latest_release_name, html_url: "https://example.com", draft: draft))
      allow(Fastlane::UI).to receive(:error)
      allow(Fastlane::UI).to receive(:user_error!)
    end

    context "when the release branch is frozen" do
      let(:latest_release_name) { "1.0.1+ios" }
      let(:draft) { true }

      it "raises an error" do
        subject
        expect(Fastlane::UI).to have_received(:user_error!).with("Release branch is frozen.")
      end
    end

    context "when the release branch is not frozen" do
      let(:latest_release_name) { "1.0.0+ios" }
      let(:draft) { false }

      it "does not raise an error" do
        subject
        expect(Fastlane::UI).not_to have_received(:user_error!)
      end
    end

    context "when unable to extract the latest marketing version" do
      let(:latest_release_name) { "1.0.0+ios" }
      let(:draft) { false }

      before do
        allow(Fastlane::Helper::GitHelper).to receive(:extract_version_from_branch_name).and_return(nil)
        allow(Fastlane::UI).to receive(:user_error!)
      end

      it "raises an error" do
        subject
        expect(Fastlane::UI).to have_received(:user_error!).with(a_string_including("Unable to extract version"))
      end
    end
  end

  describe "#unfreeze_release_branch" do
    subject { Fastlane::Helper::GitHelper.unfreeze_release_branch(release_branch, platform, "github_token") }
    let(:release_branch) { "release/ios/1.0.1" }
    let(:platform) { "ios" }

    include_context "common setup"

    before do
      allow(Fastlane::Helper::GitHelper).to receive(:delete_release)
      allow(Fastlane::Helper::GitHelper).to receive(:latest_release).and_return(double(name: latest_release_name, url: "https://example.com", draft: draft))
      allow(Fastlane::UI).to receive(:user_error!)
    end

    context "when the release branch is frozen" do
      let(:latest_release_name) { "1.0.1+ios" }
      let(:draft) { true }

      it "deletes the release" do
        subject
        expect(Fastlane::Helper::GitHelper).to have_received(:delete_release)
        expect(Fastlane::UI).not_to have_received(:user_error!)
      end
    end

    context "when the release branch is not frozen" do
      let(:latest_release_name) { "1.0.1+ios" }
      let(:draft) { false }

      it "doesn't delete the release" do
        subject
        expect(Fastlane::Helper::GitHelper).not_to have_received(:delete_release)
        expect(Fastlane::UI).not_to have_received(:user_error!)
      end
    end

    context "when unable to extract the latest marketing version" do
      let(:latest_release_name) { "1.0.0+ios" }
      let(:draft) { false }

      before do
        allow(Fastlane::Helper::GitHelper).to receive(:extract_version_from_branch_name).and_return(nil)
        allow(Fastlane::UI).to receive(:user_error!)
      end

      it "raises an error" do
        subject
        expect(Fastlane::UI).to have_received(:user_error!).with(a_string_including("Unable to extract version"))
        expect(Fastlane::Helper::GitHelper).not_to have_received(:delete_release)
      end
    end
  end

  describe "#assert_branch_has_changes" do
    subject { Fastlane::Helper::GitHelper.assert_branch_has_changes(release_branch, platform) }

    let(:release_branch) { "release/ios/1.0.0" }
    let(:platform) { "ios" }
    let(:semver) { "1.0.0" }
    let(:version) { "#{semver}+#{platform}" }

    before do
      allow(Fastlane::UI).to receive(:important)
    end

    context "when the release branch has no changes since the latest tag" do
      it "returns false and shows a message" do
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git tag --sort=-creatordate | grep '+#{platform}' | grep '#{semver}' | head -n 1").and_return("#{version}\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"#{version}\"^{}").and_return("abc123\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"origin/#{release_branch}\"").and_return("abc123\n")

        expect(subject).to be_falsey
        expect(Fastlane::UI).to have_received(:important).with("Release branch's HEAD is already tagged. Skipping automatic release.")
      end
    end

    context "when the release branch has changes since the latest tag" do
      it "returns true" do
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git tag --sort=-creatordate | grep '+#{platform}' | grep '#{semver}' | head -n 1").and_return("#{version}\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"#{version}\"^{}").and_return("abc123\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"origin/#{release_branch}\"").and_return("def456\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git diff --name-only \"#{version}\"..\"origin/#{release_branch}\"").and_return("app/file1.rb\napp/file2.rb\n")
        expect(subject).to be_truthy
      end
    end

    context "when changes are only in scripts or workflows" do
      it "returns false" do
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git tag --sort=-creatordate | grep '+#{platform}' | grep '#{semver}' | head -n 1").and_return("#{version}\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"#{version}\"^{}").and_return("abc123\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git rev-parse \"origin/#{release_branch}\"").and_return("def456\n")
        allow(Fastlane::Helper::GitHelper).to receive(:`).with("git diff --name-only \"#{version}\"..\"origin/#{release_branch}\"").and_return(".github/workflows/workflow.yml\nscripts/deploy.sh\nfastlane/Fastfile\n")
        expect(subject).to be_falsey
      end
    end
  end

  describe "#untagged_commit_sha" do
    subject { Fastlane::Helper::GitHelper.untagged_commit_sha("release_branch", platform) }

    let (:platform) { "ios" }

    before do
      allow(Fastlane::Helper::GitHelper).to receive(:release_branch_state).and_return(
        is_tagged: is_tagged,
        release_branch_sha: "abc123"
      )
    end

    context "when the release branch is tagged" do
      let (:is_tagged) { true }

      it "returns nil" do
        expect(subject).to be_nil
      end
    end

    context "when the release branch has changes since the latest tag" do
      let (:is_tagged) { false }

      it "returns the untagged commit sha" do
        expect(subject).to eq("abc123")
      end
    end
  end
end

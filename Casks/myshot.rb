cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.9"
  sha256 arm:   "338f696a8bfe8eb8afa806b6cb3e574d8623f8286cf5f074e091f2a1823b46c7",
         intel: "c8162c72c61fd741ba3e010e6f345fd7a3a1258235e0db999213c9e1e121d56e"

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end

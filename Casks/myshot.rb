cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.1"
  sha256 arm:   "9b4631550f2781e5bc952301cfb0f6de7be99c3cab98b64d06df5e3ff264df73",
         intel: "a5cc459af699c34c132075fd531e4f012a8017b230d088ef9d9286452901763f"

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

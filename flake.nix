{
  description = "Home Manager configuration of yuv";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # yana: Hermes Agent, the persona. The tools it drives (cctask, herald, say)
    # live in ~/dev/yore.
    hermes-agent.url = "github:NousResearch/hermes-agent";
  };

  outputs =
    { nixpkgs, home-manager, hermes-agent, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      homeConfigurations."yuv" = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;

        # Expose the Hermes source tree for activation-time helpers (the Nix
        # package omits the Node WhatsApp bridge script).
        extraSpecialArgs = { hermesSrc = hermes-agent; };

        # Specify your home configuration modules here, for example,
        # the path to your home.nix.
        modules = [
          ./home.nix
          hermes-agent.homeManagerModules.default
        ];

        # Optionally use extraSpecialArgs
        # to pass through arguments to home.nix
      };
    };
}

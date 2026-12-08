from kontiki.runner import cli

from kontiki_host import __version__
from kontiki_host.service import KontikiHostService


def run():
    cli.run(
        KontikiHostService,
        "Host facts (disk alerts, machine readings, Docker inventory).",
        version=__version__,
        disable_service_registration=False,
    )


if __name__ == "__main__":
    run()

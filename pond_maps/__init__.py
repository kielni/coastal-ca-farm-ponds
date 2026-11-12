import logging
import sys

from .main import maps, spec

# Layer builds log feature counts at INFO; alidade sets up no logging. Show
# only this package's INFO messages (pyogrio logs each write at INFO), on
# stdout so they follow alidade's printed "[python] building" line.
logging.basicConfig(format="    %(message)s", stream=sys.stdout)
logging.getLogger(__name__).setLevel(logging.INFO)

__all__ = ["maps", "spec"]

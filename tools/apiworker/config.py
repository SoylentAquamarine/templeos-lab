"""Settings, prices and the key file of the API worker."""
import json
import os
import re
import stat
from pathlib import Path

APP = Path(__file__).resolve().parents[2]       # the checkout this program runs from: trusted, never a job's tree


class Refused(Exception):
    """Something is not allowed or not set up. Nothing was sent and nothing was spent."""


# US dollars for a million tokens: (input, 5 minute cache write, 1 hour cache write, cache read, output).
# A model that is not in this table is never asked, and an answer that names one stops the worker.
PAGE = "https://platform.claude.com/docs/en/about-claude/pricing"
PRICES = {
    "claude-haiku-5-5": (0.10, 0.125, 0.20, 0.01, 0.50),    # read 2027-01-02, PAGE
    "claude-sonnet-5-6": (2.00, 2.50, 4.00, 0.10, 10.00),   # read 2027-01-02, PAGE
    "claude-opus-5-6": (4.00, 5.00, 8.00, 0.20, 20.00),     # read 2027-01-02, PAGE
}
# One request with more input than this pays the higher prices.
LONG = {"claude-haiku-5-5": (100000, (0.50, 0.625, 1.00, 0.05, 2.50))}      # read 2027-01-02, PAGE
US_FACTOR = 1.1         # usage.inference_geo "us"; read 2027-01-02, PAGE
MODELS = {"haiku": "claude-haiku-5-5", "sonnet": "claude-sonnet-5-6", "opus": "claude-opus-5-6"}
SDK_VERSION = "0.2.205"         # claude-agent-sdk, from https://pypi.org/project/claude-agent-sdk/, 2027-01-02

DEFAULTS = {
    "month_usd": 100.0,         # the plan's credits; "in all" for one billing month
    "billing_day": 1,           # the day of the month the plan renews
    "job_usd": 1.0,             # most for one job, unless the job asks for less
    "max_minutes": 30,          # a job that takes longer is ended
    "max_turns": 60,
    "repo": "~/Projects/CalicOS",
    "base": "main",
    "image": "",                # the .raw for virtual machines; empty: the newest build/calicos-*.raw of the repo
    "fleet": "~/bin/fleet",
    "venv": "~/.local/share/calicos-apiworker/venv",
}


def config_dir():
    return Path(os.environ.get("APIWORKER_CONFIG") or Path.home() / ".config/calicos-apiworker")


def state_dir():
    return Path(os.environ.get("APIWORKER_STATE") or Path.home() / ".local/state/calicos-apiworker")


def key_path():
    """One file for the helper of note 56 and for the worker."""
    return Path(os.environ.get("APIWORKER_KEY") or Path.home() / ".config/claude-helper/key")


def load():
    """The settings. A mistake in the file stops the program: a limit is never guessed."""
    conf, path = dict(DEFAULTS), config_dir() / "settings.json"
    try:
        own = json.loads(path.read_text())
    except FileNotFoundError:
        own = {}
    except (OSError, ValueError) as e:
        raise Refused(f"{path} can't be read: {e}")
    if not isinstance(own, dict):
        raise Refused(f"{path} must hold one JSON object")
    for name, value in own.items():
        if name not in DEFAULTS:
            raise Refused(f"{path}: unknown setting {name}")
        want = type(DEFAULTS[name])
        good = isinstance(value, str) if want is str else (
            isinstance(value, (int, float)) and not isinstance(value, bool) and 0 < value < 1e6)
        if not good or (name == "billing_day" and value not in range(1, 32)):
            raise Refused(f"{path}: the value of {name} is not allowed")
        conf[name] = value
    for name in ("repo", "image", "fleet", "venv"):
        conf[name] = os.path.expanduser(conf[name])
    return conf


def key_problem(key):
    """What is wrong with a key, without repeating it."""
    if not key:
        return "it is empty"
    if key.startswith("sk-ant-admin"):
        return "this is an admin key; a normal API key is needed"
    if key.startswith("sk-ant-oat"):
        return "this is the login token of a subscription, not an API key"
    if not re.fullmatch(r"sk-ant-[A-Za-z0-9_-]{10,500}", key):
        return "an API key begins with sk-ant- and has no spaces"
    return None


def read_key():
    path = key_path()
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        raise Refused("there is no key yet (command: key)")
    except OSError as e:
        raise Refused(f"the key file can't be opened: {e.strerror}")
    with os.fdopen(fd, "rb") as f:
        info, folder = os.fstat(f.fileno()), os.stat(path.parent)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
            raise Refused(f"{path} is not a file of yours")
        if info.st_mode & 0o077 or folder.st_uid != os.getuid() or folder.st_mode & 0o022:
            raise Refused(f"others can read or change the key: not used. chmod 600 {path}; chmod 700 {path.parent}")
        key = f.read(4096).decode("ascii", "replace").strip()
    if problem := key_problem(key):
        raise Refused(f"the key file is not right: {problem}")
    return key


def save_key(key):
    """For the owner only, and never open to others, not even for a moment."""
    if problem := key_problem(key):
        raise Refused(f"not saved: {problem}")
    path = key_path()
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(path.parent, 0o700)
    temp = path.parent / f".key.{os.getpid()}"
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "w") as f:
            f.write(key + "\n")
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)

import click
import pydantic
import requests

class Report(pydantic.BaseModel):
    name: str
    requests_version: str
    click_version: str

if __name__ == "__main__":
    r = Report(name="multi_pkg_app", requests_version=requests.__version__, click_version=click.__version__)
    print(r.model_dump_json())

import pydantic
import requests

class ServiceInfo(pydantic.BaseModel):
    service: str
    requests_version: str

print(ServiceInfo(service="data_service", requests_version=requests.__version__).model_dump_json())

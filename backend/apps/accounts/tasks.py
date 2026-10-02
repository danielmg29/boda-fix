"""Email is slow and can fail, so it never happens inside a web request: it is a task."""
from django.core.mail import send_mail
from django.tasks import task


@task()
def send_email(subject: str, body: str, to: str) -> None:
    send_mail(subject, body, None, [to])           # a failure is logged and visible in the task result

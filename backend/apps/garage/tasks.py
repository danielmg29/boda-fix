"""SMS is slow and can fail, so it is a task. In development it is only written to the log."""
import logging

from django.tasks import task

log = logging.getLogger("boda.sms")


@task()
def send_sms(phone: str, text: str) -> None:
    log.info("SMS to %s: %s", phone, text)       # a real provider (e.g. Africa's Talking) goes here

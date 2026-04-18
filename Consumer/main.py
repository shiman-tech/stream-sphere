import json
import boto3

from secret_keys import SecretKeys

secret_keys = SecretKeys()

sqs_client = boto3.client("sqs", secret_keys.REGION_NAME)

ecs_client = boto3.client("ecs", secret_keys.REGION_NAME)


def poll_sqs():
    while True:

        response = sqs_client.receive_message(
            QueueUrl=secret_keys.AWS_SQS_VIDEO_PROCESSING,
            MaxNumberOfMessages=1,
            WaitTimeSeconds=10,
        )

        for message in response.get("Messages", []):

            message_body = json.loads(message.get("Body"))
            if "Records" in message_body:
                s3_record = message_body["Records"][0]["s3"]
                bucket_name = s3_record["bucket"]["name"]
                s3_key = s3_record["object"]["key"]

                # spin up a docker container
                response = ecs_client.run_task(
                    cluster="arn:aws:ecs:ap-south-1:251736014202:cluster/Shiman26TranscoderService",
                    launchType="FARGATE",
                    taskDefinition="arn:aws:ecs:ap-south-1:251736014202:task-definition/video-transcoder:11",
                    overrides={
                        "containerOverrides": [
                            {
                                "name": "video-transcoder",
                                "environment": [
                                    {"name": "S3_BUCKET", "value": bucket_name},
                                    {"name": "S3_KEY", "value": s3_key},
                                ],
                            }
                        ]
                    },
                    networkConfiguration={
                        "awsvpcConfiguration": {
                            "subnets": [
                                "subnet-0a206199a3bf3f112",
                                "subnet-03f2d385bd0cbb630",
                                "subnet-0e86de06f00d7cd30",
                            ],
                            "assignPublicIp": "ENABLED",
                            "securityGroups": ["sg-0ab5ccfac59deabf8"],
                        }
                    },
                )
                print(response)
                sqs_client.delete_message(
                    QueueUrl=secret_keys.AWS_SQS_VIDEO_PROCESSING,
                    ReceiptHandle=message["ReceiptHandle"],
                )


poll_sqs()

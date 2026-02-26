from fastapi.testclient import TestClient


def _create_profile(client: TestClient, name: str, avatar: str = "🦊") -> dict:
    response = client.post(
        "/profiles",
        json={"name": name, "avatar": avatar, "parent_pin": "1234"},
    )
    assert response.status_code == 201
    return response.json()


def test_health_contract(client: TestClient) -> None:
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_profiles_contract(client: TestClient) -> None:
    one = _create_profile(client, "Ava", "🐼")
    two = _create_profile(client, "Leo", "🦁")

    response = client.get("/profiles")
    assert response.status_code == 200
    payload = response.json()
    assert len(payload) == 2
    assert {row["id"] for row in payload} == {one["id"], two["id"]}


def test_curriculum_contract_deterministic_when_ai_disabled(client: TestClient) -> None:
    profile = _create_profile(client, "Nia", "🐯")

    response = client.post(
        "/curriculum/next",
        json={"profile_id": profile["id"], "preferred_theme": "space", "prefer_ai": True},
    )
    assert response.status_code == 200
    payload = response.json()

    assert payload["source"] == "deterministic"
    assert payload["activity"]["activity_type"] in {
        "ten_frame",
        "number_line",
        "base_10_blocks",
        "arrays",
    }


def test_attempt_contract_updates_mastery_rewards_and_next_activity(client: TestClient) -> None:
    profile = _create_profile(client, "Milo", "🐨")

    response = client.post(
        "/attempts",
        json={
            "profile_id": profile["id"],
            "activity_type": "ten_frame",
            "skill": "counting_10",
            "correct": True,
            "response_time_ms": 1900,
        },
    )
    assert response.status_code == 201

    payload = response.json()
    assert payload["attempt"]["profile_id"] == profile["id"]
    assert payload["mastery"]["skill"] == "counting_10"
    assert payload["mastery"]["attempts_count"] == 1
    assert payload["rewards"][0]["reward_type"] == "xp"
    assert payload["next_activity"]["source"] in {"deterministic", "nas_ollama", "on_device"}

    mastery = client.get(f"/profiles/{profile['id']}/mastery")
    assert mastery.status_code == 200
    mastery_rows = mastery.json()
    assert len(mastery_rows) == 1
    assert mastery_rows[0]["skill"] == "counting_10"


def test_provider_status_contract(client: TestClient) -> None:
    response = client.get("/providers/status")
    assert response.status_code == 200
    payload = response.json()

    assert payload["active_provider"] in {"deterministic", "nas_ollama", "on_device"}
    assert "last_switch_reason" in payload
    assert isinstance(payload["providers"], list)
    provider_names = {item["name"] for item in payload["providers"]}
    assert {"deterministic", "nas_ollama", "on_device"} <= provider_names

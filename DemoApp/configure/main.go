// Command configure stores the assistant this directory describes on the router.
//
// It is the server-side half of the assistant: writing an agent config is not marked
// x-client-accessible, so the router refuses it from a phone, and the app only ever names
// the agent this leaves behind. agent.yaml says what runs it and instructions.md what it is
// told; the Go SDK reads both and syncs them in one request.
//
// Run it from DemoApp once, and again whenever the directory changes, with the key and secret
// of the Stream app the agent runs in (getstream env --target web writes them to .env):
//
//	STREAM_API_KEY=<key> STREAM_API_SECRET=<secret> go run ./configure
package main

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"slices"

	"github.com/GetStream/agents-go/acceleration"
	"github.com/GetStream/agents-go/agents"
)

// returnURL is the app's `Assistant.returnURL`: where a sign-in that an agent's tool asks for,
// such as Gmail's or Linear's, sends the person back to. The router takes it from a phone only
// when the app policy lists it, and otherwise refuses the session with a 400.
const returnURL = "io.getstream.visionagents.swiftassistant:/connected"

func main() {
	dir := flag.String("dir", ".", "the agent directory to read")
	flag.Parse()

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()

	if err := run(ctx, *dir); err != nil {
		log.Fatal(err)
	}
}

func run(ctx context.Context, dir string) error {
	agent, err := agents.New(agents.Options{Dir: dir})
	if err != nil {
		return err
	}
	config, err := agent.Sync(ctx)
	if err != nil {
		return err
	}
	fmt.Printf("agent      %s (config %s)\n", config.Name, config.Id)

	// agent.yaml cannot say which tools' steps a reply shows, or which skills the agent has,
	// so both are patched on after the sync, which leaves a field it does not mention as it
	// is. Naming any tools replaces the default of search and web_search, so those are named
	// again beside the phone's own; naming skills replaces the built-in think, recall and
	// explain, so those stay beside vision, which looks through the phone's camera on a call.
	client, err := agent.Client()
	if err != nil {
		return err
	}
	visible := []string{"search", "web_search", "get_location", "list_events", "add_reminder", "send_email", "gmail__*", "linear__*"}
	skills := []string{"think", "recall", "explain", "vision"}
	patched, err := client.PatchAgentConfigWithResponse(ctx, config.Id,
		acceleration.PatchAgentConfigJSONRequestBody{VisibleTools: &visible, Skills: &skills})
	if err != nil {
		return err
	}
	if patched.JSON200 == nil {
		return fmt.Errorf("the router refused the visible tools: %s", patched.Status())
	}
	fmt.Printf("visible    %v\n", visible)
	fmt.Printf("skills     %v\n", skills)

	if err := allowReturnURL(ctx, client); err != nil {
		return err
	}
	fmt.Printf("return url %s\n", returnURL)
	fmt.Printf("\nnext       go run ./backend, with the same STREAM_API_KEY and STREAM_API_SECRET\n")
	fmt.Printf("           put STREAM_API_KEY in Assistant.streamAPIKey, then run the SwiftAssistant scheme\n")
	return nil
}

// allowReturnURL adds returnURL to the app policy's allowed_return_urls, keeping the rest of the
// policy, since writing it replaces it whole. The Go SDK has no field for the list yet, so the
// policy is read and written as JSON.
func allowReturnURL(ctx context.Context, client *acceleration.ClientWithResponses) error {
	read, err := client.GetAppPolicyWithResponse(ctx)
	if err != nil {
		return err
	}
	if read.StatusCode() != http.StatusOK {
		return fmt.Errorf("the router would not read the app policy: %s %s", read.Status(), read.Body)
	}
	policy := map[string]json.RawMessage{}
	if err := json.Unmarshal(read.Body, &policy); err != nil {
		return fmt.Errorf("reading the app policy: %w", err)
	}
	var allowed []string
	if listed, ok := policy["allowed_return_urls"]; ok {
		if err := json.Unmarshal(listed, &allowed); err != nil {
			return fmt.Errorf("reading the app policy's allowed_return_urls: %w", err)
		}
	}
	if slices.Contains(allowed, returnURL) {
		return nil
	}
	listed, err := json.Marshal(append(allowed, returnURL))
	if err != nil {
		return err
	}
	policy["allowed_return_urls"] = listed
	// What the router adds to every answer is no part of the policy.
	delete(policy, "$schema")
	delete(policy, "duration")
	body, err := json.Marshal(policy)
	if err != nil {
		return err
	}
	written, err := client.UpdateAppPolicyWithBodyWithResponse(ctx, "application/json", bytes.NewReader(body))
	if err != nil {
		return err
	}
	if written.StatusCode() != http.StatusOK {
		return fmt.Errorf("the router refused the app's return URL: %s %s", written.Status(), written.Body)
	}
	return nil
}

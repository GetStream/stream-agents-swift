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
	"context"
	"flag"
	"fmt"
	"log"
	"os"
	"os/signal"

	"github.com/GetStream/agents-go/acceleration"
	"github.com/GetStream/agents-go/agents"
)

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
	fmt.Printf("\nnext       go run ./backend, with the same STREAM_API_KEY and STREAM_API_SECRET\n")
	fmt.Printf("           put STREAM_API_KEY in Assistant.streamAPIKey, then run the SwiftAssistant scheme\n")
	return nil
}

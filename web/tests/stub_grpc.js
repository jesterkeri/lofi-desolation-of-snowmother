// Takes the place of @mysten/sui/grpc when a test bundles the page (page_runs.test.js): the node it talks to is the test's own (fake_sui.js).
export class SuiGrpcClient {
	constructor({ network }) {
		this.network = network;
		this.core = this;
	}
	getObject(options) {
		return globalThis.__sui.getObject(options);
	}
	waitForTransaction(options) {
		return globalThis.__sui.waitForTransaction(options);
	}
}
